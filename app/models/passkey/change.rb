# A passkey added or removed, read from the audit trail, so the record outlives the passkey.
class Passkey::Change < Data.define(:passkey, :removed, :at)
  # A version holds a record's attributes only for a removal. The passkey of an addition is
  # read from its row, which exists whenever that addition is the latest change.
  def self.latest
    version = PaperTrail::Version.where(item_type: "Passkey").order(:created_at, :id).last

    new(passkey: version.reify || version.item, removed: version.event == "destroy", at: version.created_at) if version
  end

  alias_method :removed?, :removed
end
