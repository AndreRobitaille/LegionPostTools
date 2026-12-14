module Ai
  class Administration
    class Invalid < StandardError; end

    def initialize(organization, session)
      @organization = organization
      @session = session
    end

    def limit(version, value, reserve = nil)
      limit = value == "" ? nil : dollars(value, 2)
      change(version, "monthly_limit") do |settings|
        settings.meeting_reserve = reserve == "" ? 0 : dollars(reserve, 2) unless reserve.nil?
        if settings.meeting_reserve > (limit || 0)
          raise Invalid, "Set a monthly limit at least as large as the amount protected for meetings, or clear the protected amount."
        end
        settings.monthly_limit = limit
        { amount: limit, reserve: settings.meeting_reserve, effective_month: @organization.calendar_time_zone.today.beginning_of_month }
      end
    end

    def offices(version, access, billing)
      change(version, "offices") do |settings|
        ids = @organization.position_titles.ids.map(&:to_s)
        unless [ access, billing ].all? { |value| value == "" || ids.include?(value) }
          raise Invalid, "Choose offices from this Post."
        end
        settings.assign_attributes(access_office_id: access.presence, billing_office_id: billing.presence)
        settings.slice(:access_office_id, :billing_office_id)
      end
    end

    def workflow(version, workflow, state, selections)
      change(version, "workflow") do |settings|
        raise Invalid, "Choose a workflow and its status." unless settings.available_workflows.key?(workflow) && state.in?(%w[on paused])

        settings.paused = settings.paused - [ workflow ]
        settings.paused << workflow if state == "paused"
        choices = settings.stages(workflow).keys.index_with do |stage|
          choice = selections.fetch(stage, {}).slice("model", "reasoning")
          raise Invalid, "Choose a supported model and reasoning level." unless
            (Ai::Pricing.selectable(stage) + [ "" ]).include?(choice["model"]) && (AiSetting::EFFORTS + [ "" ]).include?(choice["reasoning"])

          choice.compact_blank
        end
        settings.overrides = settings.overrides.merge(choices).compact_blank
        { workflow:, state:, choices: }
      end
    end

    def credential(version, action, key)
      require_recent!
      if action == "replace"
        models = Connection.models(key)
        raise Invalid, "OpenAI could not verify that key. Check the key and its model list permission. The current key is unchanged." unless models
      elsif action != "remove"
        raise Invalid, "Choose a key action."
      end
      change(version, "key_#{action}") do |settings|
        require_recent!
        if MinutesDraftRun.joins(:meeting_minutes).where(meeting_minutes: { organization_id: @organization.id }).active.exists?
          raise Invalid, "Wait for active minutes drafts to finish before changing keys."
        end
        if action == "replace"
          settings.replace_key!(key)
          AiModelCheck.find_or_initialize_by(organization: @organization).record(key, models, Time.current)
        else
          settings.api_key_ciphertext = nil
        end
        { source: settings.key_source }
      end
    end

    def reconcile(id, amount, version)
      @organization.with_lock do
        authorize!
        attempt = AiAttempt.where(organization: @organization).dispatched.lock.find(id)
        raise Invalid, "Reload activity and check the latest charge." unless version == attempt.updated_at.iso8601(6)
        raise Invalid, "Wait for processing to finish." if attempt.status == "pending" && attempt.updated_at > 1.day.ago

        previous = attempt.confirmed
        attempt.update!(confirmed: dollars(amount, 9))
        log("reconciliation", { attempt_id: attempt.id, previous:, amount: attempt.confirmed, effective_month: attempt.period })
      end
    end

    private

    def dollars(value, places)
      raise Invalid, "Enter a nonnegative dollar amount with up to #{places} decimal places." unless
        value.is_a?(String) && value.match?(/\A\d{1,8}(?:\.\d{1,#{places}})?\z/)
      BigDecimal(value)
    end

    def change(version, action)
      @organization.with_lock do
        authorize!
        settings = AiSetting.for(@organization)
        raise Invalid, "Another administrator changed these settings. Check the latest values and try again." unless version == settings.version.to_s

        details = yield settings
        settings.save!
        log(action, details)
      end
    end

    def authorize!
      @actor = @session.reload.user
      raise Invalid, "You no longer have permission to make this change." if @actor.disabled_at || !@actor.can?("manage_settings")
    end

    def require_recent!
      raise Invalid, "Confirm your identity again before changing the key." unless @session.recently_authenticated?
    end

    def log(action, details)
      AiSettingChange.create!(organization: @organization, actor: @actor, action:, details:)
    end
  end
end
