module ReactiveAdmin
  # The stateless half of Mcp::OAuth: discovery, the authorization request and the token endpoint. None of
  # it reads the session; approving happens on the consent page and OauthConsentsController.
  class OauthController < ActionController::Base
    protect_from_forgery with: :exception
    before_action { request.session_options[:skip] = true }
    before_action { head :not_found unless Mcp::OAuth.enabled? }
    after_action { response.cache_control.replace(no_store: true) }

    def authorization_server = render(json: Mcp::OAuth.authorization_server_metadata)

    # RFC 9728 puts the resource's path after the well-known path; this server describes only the MCP endpoint.
    def protected_resource
      path = request.path_parameters[:resource_path]
      return head(:not_found) unless path.nil? || "/#{path}" == Mcp::OAuth.mcp_path

      render json: Mcp::OAuth.protected_resource_metadata
    end

    def authorize
      request_params = Mcp::OAuth.authorization_request(params.to_unsafe_h)
      redirect_to Mcp::OAuth.consent_url(request_params), allow_other_host: true
    rescue Mcp::OAuth::Error => e
      rejected(e)
      if e.callback
        redirect_to e.callback, allow_other_host: true
      else
        render plain: "#{e.message} Start again from your MCP client.", status: :bad_request
      end
    end

    def token
      user, body = Mcp::OAuth.exchange(params)
      Audit.publish(:oauth_token, self, user_id: user.id, client_id: params[:client_id], channel: "oauth")
      response.headers["Pragma"] = "no-cache"
      render json: body
    rescue Mcp::OAuth::Error => e
      rejected(e)
      render json: {error: e.code, error_description: e.message}, status: (e.code == "invalid_client") ? :unauthorized : :bad_request
    end

    private

    # Public clients post a code to the token endpoint with no cookie or CSRF token, and the session is skipped,
    # so a forged request has nothing to ride on. As the MCP endpoint does for bearer requests.
    def verified_request? = action_name == "token" || super

    def rejected(error)
      # Anyone can call these endpoints, so only requests naming an allowlisted client reach the audit trail.
      client_id = params[:client_id]
      return unless client_id.is_a?(String) && Mcp::OAuth.client(client_id)

      Audit.publish(:oauth_rejected, self, user_id: nil, client_id:, channel: "oauth", status: "rejected", error: error.code)
    end
  end
end
