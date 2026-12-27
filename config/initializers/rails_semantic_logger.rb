# Payment, credit and passkey-recovery links carry their token in the path, which
# filter_parameters does not reach. A token holds no dot, so the router reads one after it
# as the start of a format: the segment is then the token and that format.
module RequestPathWithoutToken
  def process_action(event)
    token = event.payload[:request]&.path_parameters&.dig(:token)
    return super unless token

    event = event.dup
    location, separator, query = event.payload[:path].partition("?")
    location = location.split("/").map do |segment|
      decoded = CGI.unescapeURIComponent(segment)
      decoded == token || decoded.start_with?("#{token}.") ? "[FILTERED]" : segment
    end.join("/")
    event.payload = event.payload.merge(path: "#{location}#{separator}#{query}")
    super
  end
end

RailsSemanticLogger::ActionController::LogSubscriber.prepend RequestPathWithoutToken

# The Rack middleware logs the path at debug level before any route has matched,
# so there are no path parameters to compare with.
module StartedRequestWithoutToken
  private
    def started_request_message(request)
      super.tap { it[:payload][:path] = RequestPathFilter.filter(it[:payload][:path]) }
    end
end

RailsSemanticLogger::Rack::Logger.prepend StartedRequestWithoutToken
