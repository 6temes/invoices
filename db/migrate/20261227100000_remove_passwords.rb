class RemovePasswords < ActiveRecord::Migration[8.1]
  def up
    # A session may have been started with a password, so none outlives the passwords: every
    # browser signs in again with a passkey.
    execute "DELETE FROM sessions"
    remove_column :users, :password_digest
  end

  # Restores the column, not the passwords: the digests are gone.
  def down
    add_column :users, :password_digest, :string, default: "", null: false
    change_column_default :users, :password_digest, nil
  end
end
