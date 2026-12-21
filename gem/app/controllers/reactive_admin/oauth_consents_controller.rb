module ReactiveAdmin
  # Authorize and Deny on the consent page. An ActiveAdmin controller, so the host's admin authentication,
  # authorization of the admin itself and CSRF apply; the user approving is ReactiveAdmin.current_user.
  class OauthConsentsController < ApiController
    protect_from_forgery with: :exception
    before_action { head :not_found unless Mcp::OAuth.enabled? }
    before_action :authorize_root!
    before_action :require_same_origin
    after_action { response.headers["X-Frame-Options"] = "DENY" }

    def create
      request_params = Mcp::OAuth.open_request(params[:mcp_request])
      return render(plain: "This request expired. Start again from your MCP client.", status: :bad_request) unless request_params

      user = ReactiveAdmin.current_user(self)
      unless approvable?(user)
        return render(plain: "You can't approve MCP access right now.", status: :forbidden)
      end

      client_id = request_params["client_id"]
      if params[:decision] == "allow"
        Audit.publish(:oauth_authorized, self, user_id: user.id, client_id:, channel: "oauth")
        found = {code: Mcp::OAuth.issue_code(request_params, user)}
      else
        Audit.publish(:oauth_denied, self, user_id: user.id, client_id:, channel: "oauth")
        found = {error: "access_denied"}
      end
      redirect_to Mcp::OAuth.callback(request_params["redirect_uri"], found.merge(state: request_params["state"])), allow_other_host: true, status: :see_other
    end

    private

    def approvable?(user)
      user && ReactiveAdmin.config.mcp.enabled_for?(user) && Mcp::OAuth.eligible?(user, request:, consented_at: Time.current)
    end

    # Belt and braces over the CSRF token: only this site's own pages may submit an approval.
    def require_same_origin
      site = request.headers["Sec-Fetch-Site"]
      origin = request.headers["Origin"]
      foreign = (site.present? && !%w[same-origin none].include?(site)) || (origin.present? && !Mcp::OAuth.same_url?(origin, Mcp::OAuth.issuer))
      render(plain: "Approve from the admin itself.", status: :forbidden) if foreign
    end
  end
end
