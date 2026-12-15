class RemovePurposeFromApiTokens < ActiveRecord::Migration[8.1]
  def up
    # Once the column is gone every token opens the MCP server, so only agent tokens are kept.
    execute "DELETE FROM api_tokens WHERE purpose != 'agent'"
    remove_column :api_tokens, :purpose
  end

  def down
    add_column :api_tokens, :purpose, :string, default: "agent", null: false
    change_column_default :api_tokens, :purpose, "chrome_extension"
  end
end
