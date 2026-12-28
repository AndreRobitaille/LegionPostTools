module HistorySubmissions
  module Links
    module_function

    def origin
      value = ENV["HISTORY_PUBLIC_ORIGIN"].to_s
      value if value.match?(%r{\Ahttps://[a-z0-9-]+(?:\.[a-z0-9-]+)+\z}i)
    end

    def item?(url)
      return false unless origin && url.is_a?(String) && url.length <= 1_024 && url.start_with?("#{origin}/history")

      path = url.delete_prefix("#{origin}/history")
      return false if path.in?([ "", "/", "/explore", "/explore/" ])

      path.match?(%r{\A(?:/[a-z0-9][a-z0-9_-]*)*/?(?:#[a-z0-9][a-z0-9_-]*)?\z}i)
    end
  end
end
