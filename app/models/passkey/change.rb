# A passkey added or removed, read from the audit trail, so the record outlives the passkey.
class Passkey::Change < Data.define(:passkey, :removed, :at)
  # A version holds a record's attributes only for a removal, so the passkey of an addition is
  # read from its row. That row is gone once the passkey is removed, and the removal is then
  # the later change.
  def self.latest_for(user)
    PaperTrail::Version.where(item_type: "Passkey").order(created_at: :desc, id: :desc).lazy.filter_map do |version|
      passkey = version.reify || version.item

      new(passkey:, removed: version.event == "destroy", at: version.created_at) if passkey&.user_id == user.id
    end.first
  end

  alias_method :removed?, :removed
end
