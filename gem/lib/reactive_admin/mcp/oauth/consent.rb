module ReactiveAdmin
  module Mcp
    module OAuth
      # The content of the page that calls `connections_page`, drawn in its Arbre context. The buttons post
      # outside the admin, so the new admin submits them as top-window forms and the redirect to the
      # client's loopback callback is a real navigation.
      class Consent
        def initialize(view) = @view = view

        def render
          reference = @view.params[:mcp_request]
          return @view.para("Connect an MCP client to #{OAuth.resource}. Access lasts #{hours} hours, then the client asks again.") if reference.blank?

          request = OAuth.open_request(reference)
          return @view.para("This request expired. Start again from your MCP client.") unless request

          user = ReactiveAdmin.current_user(@view.controller)
          return @view.para("You can't approve MCP access right now.") unless approvable?(user)

          ask(request, reference, user)
        end

        private

        def approvable?(user)
          user && ReactiveAdmin.config.mcp.enabled_for?(user) && OAuth.eligible?(user, request: @view.request, consented_at: Time.current)
        end

        def ask(request, reference, user)
          callback = request["redirect_uri"].delete_prefix("http://")
          view = @view
          path = "#{OAuth.config.path}/authorize"
          @view.panel("#{OAuth.client_name(request["client_id"])} wants read-only access to the admin as #{view.display_name(user)}") do
            view.para "It reads what you can read here and can't change anything. Masked values stay masked. Access lasts #{hours} hours."
            view.para "It returns to #{callback}, an app on this computer. Only approve if you just started this from your terminal."
            view.div do
              view.text_node view.button_to("Authorize", path, method: :post, params: {mcp_request: reference, decision: "allow"})
              view.text_node view.button_to("Deny", path, method: :post, params: {mcp_request: reference, decision: "deny"})
            end
          end
        end

        def hours = ACCESS_TTL.in_hours.to_i
      end
    end
  end
end
