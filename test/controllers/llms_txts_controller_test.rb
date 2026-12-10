require "test_helper"

class LlmsTxtsControllerTest < ActionDispatch::IntegrationTest
  test "describes the MCP server to visiting agents without a login" do
    get "/llms.txt"

    assert_response :success
    assert_equal "text/markdown", response.media_type
    assert_equal "# Invoices", response.body.lines.first.chomp
    assert_includes response.body, "- [MCP endpoint](http://example.com/mcp): "
    assert_includes response.body, "There is no OAuth flow"
  end

  test "links the MCP endpoint on the canonical host, whatever host the request names" do
    get "/llms.txt", headers: { "X-Forwarded-Host" => "example.com:6666" }

    assert_includes response.body, "](http://example.com/mcp)"
  end

  test "lists every tool the MCP server exposes" do
    get "/llms.txt"

    %w[ get_invoice list_clients list_invoices mark_invoice_paid ].each do |tool_name|
      assert_match(/^- `#{tool_name}`: \S/, response.body)
    end
  end

  test "is cached for an hour, not for the year static files get" do
    get "/llms.txt"

    assert_equal "max-age=3600, public", response.headers["Cache-Control"]
  end
end
