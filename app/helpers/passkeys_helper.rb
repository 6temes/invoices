module PasskeysHelper
  # The data attributes of a form that runs a passkey ceremony before it is sent.
  def passkey_ceremony_data(ceremony, challenge_url:)
    {
      action: "submit->passkey##{ceremony} turbo:submit-end->passkey#clear turbo:morph@document->passkey#detect",
      controller: "passkey",
      passkey_challenge_url_value: challenge_url
    }
  end

  def passkey_change_summary(change)
    event = case
    when change.removed? then "Removed"
    when change.passkey.recovery? then "Added through a recovery link"
    else "Added"
    end

    "#{event}: #{change.passkey.name}, #{l change.at, format: :long}"
  end

  def passkey_removal_warning(passkey, last:)
    warning = "Remove the passkey #{passkey.name}? Every other browser will be signed out."
    warning << " This is your last passkey: after this, the emailed link is the only way in." if last
    warning
  end

  def passkey_storage(passkey)
    case
    when passkey.synced? then "Synced"
    when passkey.backup_eligible? then "Not synced yet"
    else "This device only"
    end
  end
end
