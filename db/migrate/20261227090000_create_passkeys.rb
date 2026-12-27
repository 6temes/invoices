class CreatePasskeys < ActiveRecord::Migration[8.1]
  def change
    create_table :passkeys do |t|
      t.references :user, null: false, foreign_key: true
      t.string :external_id, null: false
      t.string :public_key, null: false
      t.integer :sign_count, null: false, default: 0
      t.string :name, null: false
      t.string :added_via, null: false
      t.string :transports
      t.string :aaguid
      t.boolean :backup_eligible, null: false, default: false
      t.boolean :backed_up, null: false, default: false
      t.datetime :last_used_at
      t.timestamps

      t.index :external_id, unique: true
    end

    add_column :users, :webauthn_id, :string
    add_column :users, :passkey_generation, :integer, null: false, default: 0
    add_column :users, :passkey_recovery_sent_at, :datetime

    reversible do |direction|
      direction.up do
        select_values("SELECT id FROM users").each do |id|
          execute "UPDATE users SET webauthn_id = #{quote(SecureRandom.urlsafe_base64(64))} WHERE id = #{id.to_i}"
        end
      end
    end

    change_column_null :users, :webauthn_id, false
    add_index :users, :webauthn_id, unique: true
  end
end
