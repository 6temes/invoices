import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ['button', 'credential', 'unsupported', 'cancelled', 'duplicate', 'limited', 'stale', 'failed']
  static values = { challengeUrl: String }

  #abort = null

  connect () {
    this.detect()
  }

  disconnect () {
    this.#abort?.abort()
  }

  // A page morph puts the server's markup back without connecting again.
  detect () {
    const supported = ['parseCreationOptionsFromJSON', 'parseRequestOptionsFromJSON'].every(
      parser => typeof window.PublicKeyCredential?.[parser] === 'function'
    )

    this.buttonTarget.hidden = !supported
    this.unsupportedTarget.hidden = supported
  }

  authenticate (event) {
    this.#perform(event, (options, signal) => navigator.credentials.get({
      publicKey: PublicKeyCredential.parseRequestOptionsFromJSON(options), signal
    }))
  }

  register (event) {
    this.#perform(event, (options, signal) => navigator.credentials.create({
      publicKey: PublicKeyCredential.parseCreationOptionsFromJSON(options), signal
    }))
  }

  clear () {
    this.credentialTarget.value = ''
  }

  // The form is submitted twice: by the user, which starts the ceremony, and by the ceremony,
  // which has filled the credential field by then.
  async #perform (event, prompt) {
    if (this.credentialTarget.value) return

    event.preventDefault()
    this.#abort = new AbortController()
    this.buttonTarget.disabled = true
    this.#show(null)

    try {
      const credential = await prompt(await this.#requestOptions(), this.#abort.signal)
      this.credentialTarget.value = JSON.stringify(credential)
    } catch (error) {
      this.#explain(error)
      return
    } finally {
      this.buttonTarget.disabled = false
    }

    this.element.requestSubmit(this.buttonTarget)
  }

  async #requestOptions () {
    const response = await fetch(this.challengeUrlValue, {
      method: 'POST',
      headers: { Accept: 'application/json', 'X-CSRF-Token': document.head.querySelector('meta[name="csrf-token"]')?.content },
      redirect: 'manual',
      signal: this.#abort.signal
    })
    if (response.status === 429) throw new DOMException('Too many challenges', 'RateLimitedError')
    if (!response.ok) throw new DOMException('No challenge', 'StaleChallengeError')

    return response.json()
  }

  #explain (error) {
    switch (error.name) {
      case 'AbortError':
        return
      case 'InvalidStateError':
        return this.#show(this.hasDuplicateTarget ? this.duplicateTarget : this.failedTarget)
      case 'NotAllowedError':
        return this.#show(this.cancelledTarget)
      case 'RateLimitedError':
        return this.#show(this.limitedTarget)
      case 'StaleChallengeError':
        return this.#show(this.staleTarget)
      default:
        this.#show(this.failedTarget)
        throw error
    }
  }

  #show (message) {
    for (const target of [this.cancelledTarget, this.failedTarget, this.limitedTarget, this.staleTarget, ...this.duplicateTargets]) {
      target.hidden = target !== message
    }
  }
}
