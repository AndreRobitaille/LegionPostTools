module Admin
  class AiManagementController < BaseController
    before_action :no_store
    before_action :load_settings
    rate_limit to: 10, within: 5.minutes, only: %i[check credential], by: -> { current_user.id.to_s },
      with: -> { back_to("provider", alert: "Please wait a few minutes and try again.") }

    rescue_from Ai::Administration::Invalid, with: ->(error) { back_to(@tab, alert: error.message) }
    rescue_from ActiveRecord::RecordNotFound, with: -> { head :not_found }

    def show
      @tab = params[:tab].presence_in(%w[usage activity settings provider estimate]) || "plan"
      if @tab.in?(%w[plan estimate provider])
        @check = AiModelCheck.find_or_initialize_by(organization: @organization)
        @connection = @check.connection_status(@settings.api_key)
        @models = @settings.active_models
        @missing = @connection == :listed ? @models.reject { |_, model| @check.available.include?(model) } : {}
        @retirements = @check.retirements.slice(*@models.values)
        @changed_prices = @check.price_changes & @models.values
      end
      case @tab
      when "plan", "estimate"
        @report = Ai::Report.new(@organization, nil)
        @forecast = Ai::Forecast.new(@settings, @report)
        if @tab == "plan"
          @saving = Ai::Recommendations.new(@settings, @forecast, @check, @connection).saving
        else
          estimates
        end
      when "usage", "activity"
        @report = Ai::Report.new(@organization, params[:month])
        @spending = Ai::Spending.new(@organization, @report) if @tab == "usage"
        activity if @tab == "activity"
      when "provider"
        @offices = @organization.position_titles.order(:display_order).pluck(:name, :id)
        @last_success = AiAttempt.where(organization: @organization, status: "succeeded").maximum(:created_at)
      when "settings"
        @changes = AiSettingChange.where(organization: @organization).includes(actor: :person).order(id: :desc).limit(20)
      end
    end

    def limit
      @tab = "settings"
      @admin.limit(params[:version], params.fetch(:monthly_limit), params[:meeting_reserve])
      back_to(@tab, notice: "Monthly limit saved.")
    end

    def offices
      @tab = "provider"
      @admin.offices(params[:version], params[:access_office_id], params[:billing_office_id])
      back_to(@tab, notice: "Responsible offices saved.")
    end

    def workflow
      @tab = "settings"
      selections = params.expect(choices: AiSetting::STAGES.keys.index_with { %i[model reasoning] }).to_h
      @admin.workflow(params[:version], params[:workflow], params[:state], selections)
      back_to(@tab, notice: "Workflow settings saved. No work was started.")
    end

    def check
      if AiModelCheck.refresh(@organization)
        back_to("provider", notice: "OpenAI accepted the key and returned its model list. No content was generated.")
      else
        back_to("provider", alert: "Could not list OpenAI models. Check the key, its permissions and the connection.")
      end
    end

    def credential
      @tab = "provider"
      @admin.credential(params[:version], params[:operation], params[:api_key].to_s.strip)
      back_to(@tab, notice: "OpenAI key settings updated.")
    end

    def reconcile
      @tab = "activity"
      @admin.reconcile(params[:attempt_id], params[:amount], params[:version])
      back_to(@tab, notice: "Confirmed charge recorded.")
    end

    private

    def estimates
      @kind = params[:kind].presence_in(%w[meeting history]) || (@models.key?("discovery") ? "history" : "meeting")
      @quantity = params[:quantity].to_s.presence || "12"
      @quote = @kind == "history" ? @forecast.project_quote : @forecast.meeting_quote
      @estimate = @quote&.times(@quantity.to_i) if @quantity.match?(/\A[1-9]\d{0,2}\z/)
      @stage = params[:stage].presence_in(AiSetting::STAGES.keys) || (@models.key?("discovery") ? "discovery" : "minutes")
      current = @settings.configuration(@stage).fetch("model")
      @model = params[:model].presence_in(Ai::Pricing::RATES.keys) || (current == "gpt-6.3-astra" ? "gpt-6-astra" : "gpt-6.3-astra")
      @comparison = @forecast.compare(@stage, @model)
    end

    def load_settings
      @organization = Organization.first!
      @settings = AiSetting.for(@organization)
      @admin = Ai::Administration.new(@organization, Current.session)
    end

    def back_to(tab, **flash)
      redirect_to admin_ai_management_path(tab:, month: params[:month].to_s[/\A\d{4}-\d{2}\z/]), status: :see_other, **flash
    end

    def activity
      @filter = params[:filter].presence_in(Ai::Report::FILTERS.keys)
      @workflow = params[:workflow].presence_in(AiSetting::WORKFLOWS.keys)
      @page = params[:page].to_s.to_i.clamp(1, 1_000_000)
      scope = @report.filtered(@filter, @workflow).order(created_at: :desc, id: :desc)
      @work = params[:work].to_s[/\A(?:meeting|project|minutes|history)-[1-9]\d{0,17}\z/]
      if @work
        kind, id = @work.split("-")
        scope = case kind
        when "meeting"
          @meeting = @organization.meetings.find(id)
          scope.where(meeting_id: id, project: false)
        when "project"
          scope.where(project: true, task_id: id).or(scope.where(project: true, task_id: nil, source_id: id))
        else
          scope.where(workflow: kind, source_id: id)
        end
      end
      @entries = scope.offset((@page - 1) * Ai::Report::PAGE_SIZE).limit(Ai::Report::PAGE_SIZE + 1).to_a
      @more = @entries.size > Ai::Report::PAGE_SIZE
      @entries.pop if @more
      ids = @entries.group_by(&:workflow).transform_values { |entries| entries.map(&:source_id) }
      @meetings = MinutesDraftRun.joins(:meeting_minutes).where(id: ids["minutes"], meeting_minutes: { organization_id: @organization.id })
        .pluck(:id, "meeting_minutes.meeting_id").to_h
      @histories = EndeavorHistoryRun.joins(:endeavor).where(id: ids["history"], endeavors: { organization_id: @organization.id })
        .pluck(:id, :endeavor_id, "endeavor_history_runs.status", :error_category).index_by(&:first)
    end
  end
end
