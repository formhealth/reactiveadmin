module ReactiveAdmin
  # The stateless half of Mcp::OAuth: discovery, the authorization request and the token endpoint. None of
  # it reads the session; approving happens on the consent page and OauthConsentsController.
  class OauthController < ActionController::Base
    # Public clients post here without a cookie, so there is nothing for a forged request to ride on.
    skip_forgery_protection
    before_action { head :not_found unless Mcp::OAuth.enabled? }
    after_action { response.cache_control.replace(no_store: true) }

    def authorization_server = render(json: Mcp::OAuth.authorization_server_metadata)

    def protected_resource = render(json: Mcp::OAuth.protected_resource_metadata)

    def authorize
      request_params = Mcp::OAuth.authorization_request(params.to_unsafe_h)
      redirect_to Mcp::OAuth.consent_url(request_params), allow_other_host: true
    rescue Mcp::OAuth::Error => e
      rejected(e)
      if e.redirectable?
        redirect_to Mcp::OAuth.callback(params[:redirect_uri], error: e.code, error_description: e.message, state: params[:state].presence), allow_other_host: true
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

    def rejected(error)
      # Anyone can call these endpoints, so only an allowlisted client_id reaches the audit trail.
      client_id = params[:client_id] if params[:client_id].is_a?(String) && Mcp::OAuth.client(params[:client_id])
      Audit.publish(:oauth_rejected, self, user_id: nil, client_id:, channel: "oauth", status: "rejected", error: error.code)
    end
  end
end
