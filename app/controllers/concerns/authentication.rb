module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      Session.resume(cookies.encrypted[:session_id]) if cookies.encrypted[:session_id]
    end

    def request_authentication
      # Only a page can be returned to: the path of a form posted from a signed-out tab answers 404 to a GET.
      session[:return_to_after_authenticating] = request.path if request.get? || request.head?
      # main_app avoids inheriting a mounted engine's default_url_options (e.g. Mission
      # Control Jobs injects server_id: nil), which otherwise breaks new_session_path.
      redirect_to main_app.new_session_path
    end

    def after_authentication_url
      url = session.delete(:return_to_after_authenticating)
      url.present? && url.start_with?("/") && !url.start_with?("//") ? url : root_url
    end

    def start_new_session_for(user)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Current.session = session
        cookies.encrypted[:session_id] = { value: session.id, httponly: true, same_site: :strict, secure: Rails.env.production?, expires: Session::LIFETIME }
      end
    end

    def terminate_session
      Current.session.destroy
      cookies.delete(:session_id)
    end
end
