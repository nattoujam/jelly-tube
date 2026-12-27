# frozen_string_literal: true

# password の再設定、ログインの記憶、メールの確認を使わないので、その列を消す
class RemoveUnusedDeviseColumnsFromUsers < ActiveRecord::Migration[8.1]
  def change
    remove_index :users, :reset_password_token, unique: true
    remove_index :users, :confirmation_token, unique: true
    remove_index :users, :nickname, unique: true

    change_table :users, bulk: true do |t|
      t.remove :reset_password_token, :confirmation_token, :unconfirmed_email, :nickname, type: :string
      t.remove :reset_password_sent_at, :remember_created_at, :confirmed_at, :confirmation_sent_at, type: :datetime
      t.remove :allow_password_change, type: :boolean, default: false
    end
  end
end
