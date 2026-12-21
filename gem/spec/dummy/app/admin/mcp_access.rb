ActiveAdmin.register_page "MCP Access" do
  menu false
  ReactiveAdmin::Mcp::OAuth.connections_page(self)
end
