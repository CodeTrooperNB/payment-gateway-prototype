import { Controller } from "@hotwired/stimulus"

/**
 * Stimulus controller for Stripe payment integration
 *
 * Manages both Express Checkout (Apple Pay, Google Pay, Link) and traditional
 * card payments using Stripe Elements. Handles payment intent creation,
 * confirmation, and redirects to result page.
 *
 * Targets:
 *   - status: Element to display payment status messages
 *   - expressCheckout: Container for Express Checkout Element
 *   - card: Container for Card Element
 *   - cardSubmit: Button to submit card payment
 *
 * Values:
 *   - publishableKey: Stripe publishable key
 *   - amount: Payment amount in cents
 *   - currency: Three-letter ISO currency code (e.g., "usd")
 *   - country: Country code (unused, kept for compatibility)
 *   - label: Payment label (unused, kept for compatibility)
 *
 * Usage in HTML:
 *   <div data-controller="payment-request"
 *        data-payment-request-publishable-key-value="pk_test_..."
 *        data-payment-request-amount-value="1000"
 *        data-payment-request-currency-value="usd">
 *     <div data-payment-request-target="status"></div>
 *     <div data-payment-request-target="expressCheckout"></div>
 *     <div data-payment-request-target="card"></div>
 *     <button data-payment-request-target="cardSubmit"
 *             data-action="click->payment-request#handleCardSubmit">Pay</button>
 *   </div>
 */
export default class extends Controller {
  static targets = ["status", "expressCheckout", "card", "cardSubmit"]
  static values = {
    publishableKey: String,
    amount: Number,
    currency: String,
    country: String,
    label: String
  }

  /**
   * Lifecycle method called when controller connects to the DOM
   * Initializes Stripe.js and mounts payment elements
   */
  connect() {
    if (!window.Stripe || !this.publishableKeyValue) {
      this.setStatus("Stripe.js or publishable key missing")
      return
    }

    this.stripe = window.Stripe(this.publishableKeyValue)
    this.mountExpressCheckout().then()
    this.mountCard().then()
  }

  /**
   * Mounts the Express Checkout Element for Apple Pay, Google Pay, and Link
   *
   * Sets up event handlers for:
   *   - ready: Checks if express methods are available
   *   - click: Configures checkout options
   *   - confirm: Handles payment confirmation
   *
   * @async
   */
  async mountExpressCheckout() {
    try {
      // Create Elements instance with mode set to payment
      this.elements = this.stripe.elements({
        mode: 'payment',
        amount: this.amountValue,
        currency: this.currencyValue,
        paymentMethodCreation: 'manual'
      })

      // Create the Express Checkout Element
      const expressCheckoutElement = this.elements.create('expressCheckout', {
        buttonHeight: 44,
        buttonTheme: {
          applePay: 'black',
          googlePay: 'black'
        },
        paymentMethodOrder: ['apple_pay', 'google_pay', 'link']
      })

      // Listen for when the element is ready
      expressCheckoutElement.on('ready', ({ availablePaymentMethods }) => {
        if (!availablePaymentMethods) {
          this.hideButton()
          this.setStatus("Express checkout not available on this device/browser")
        } else {
          this.setStatus("Ready to pay")
        }
      })

      // Handle the click event (user clicked a payment button)
      expressCheckoutElement.on('click', (event) => {
        const options = {
          emailRequired: true,
          phoneNumberRequired: false,
          shippingAddressRequired: false
        }
        event.resolve(options)
      })

      // Handle when payment method is confirmed
      expressCheckoutElement.on('confirm', async (event) => {
        await this.handlePaymentConfirm(event)
      })

      // Mount the element
      expressCheckoutElement.mount(this.expressCheckoutTarget)

    } catch (err) {
      console.error("Error mounting Express Checkout:", err)
      this.setStatus(`Setup error: ${err.message}`)
    }
  }

  /**
   * Mounts the Card Element for traditional credit card payments
   *
   * Creates a Stripe Elements instance if not already created by
   * mountExpressCheckout(), then mounts the card input field.
   *
   * @async
   */
  async mountCard() {
    try {
      if (!this.cardTarget) return
      if (!this.elements) {
        this.elements = this.stripe.elements({
          mode: 'payment',
          amount: this.amountValue,
          currency: this.currencyValue,
          paymentMethodCreation: 'manual'
        })
      }
      this.cardElement = this.elements.create('card')
      this.cardElement.mount(this.cardTarget)
    } catch (err) {
      console.error("Error mounting Card Element:", err)
      this.setStatus(`Card setup error: ${err.message}`)
    }
  }

  /**
   * Handles payment confirmation for Express Checkout
   *
   * Flow:
   *   1. Creates payment intent on server
   *   2. Confirms payment with Stripe using client-side SDK
   *   3. Redirects to result page on success
   *
   * @async
   * @param {Object} event - Express Checkout confirm event containing billing details
   */
  async handlePaymentConfirm(event) {
    try {
      this.setStatus("Processing payment...")

      // Create PaymentIntent on your server
      const response = await fetch("/payment_intents/create_for_express", {
        method: "POST",
        headers: this.headers(),
        body: JSON.stringify({
          amount: this.amountValue,
          currency: this.currencyValue,
          payment_method_types: ['card']
        })
      })

      const data = await response.json()

      if (!response.ok) {
        throw new Error(data.error || "Payment failed while creating intent")
      }

      // Confirm the payment with the client secret
      const { error: confirmError, paymentIntent } = await this.stripe.confirmPayment({
        elements: this.elements,
        clientSecret: data.client_secret,
        confirmParams: {
          return_url: `${window.location.origin}/payment_intents/payment_result`,
          payment_method_data: {
            billing_details: {
              email: event.billingDetails?.email,
              name: event.billingDetails?.name,
              phone: event.billingDetails?.phone,
              address: event.billingDetails?.address
            }
          }
        },
        redirect: 'if_required'
      })

      if (confirmError) {
        throw confirmError
      }

      // Payment succeeded without redirect
      this.setStatus("Payment succeeded!")

      // Redirect to success page after short delay
      setTimeout(() => {
        window.location.href = `/payment_intents/payment_result?payment_intent=${paymentIntent.id}&redirect_status=succeeded`
      }, 1500)

    } catch (err) {
      const message = err?.message || "Payment failed"
      console.error("Express Checkout error:", err)
      this.setStatus(`Payment failed: ${message}`)
    }
  }

  /**
   * Handles card payment submission
   *
   * Called when user clicks the card payment submit button.
   * Creates payment intent, confirms with card details, and redirects.
   *
   * @async
   */
  async handleCardSubmit() {
    if (!this.cardElement) {
      this.setStatus("Card form not ready")
      return
    }

    try {
      this.cardSubmitTarget?.setAttribute("disabled", "disabled")
      this.setStatus("Processing card payment...")

      const response = await fetch("/payment_intents/create_for_express", {
        method: "POST",
        headers: this.headers(),
        body: JSON.stringify({
          amount: this.amountValue,
          currency: this.currencyValue,
          payment_method_types: ['card']
        })
      })

      const data = await response.json()
      if (!response.ok) {
        throw new Error(data.error || "Payment failed while creating intent")
      }

      const { paymentIntent, error } = await this.stripe.confirmCardPayment(
        data.client_secret,
        {
          payment_method: {
            card: this.cardElement
          },
          return_url: `${window.location.origin}/payment_intents/payment_result`
        }
      )

      if (error) {
        throw error
      }

      // Payment succeeded
      this.setStatus("Payment succeeded!")

      // Redirect to success page after short delay
      setTimeout(() => {
        window.location.href = `/payment_intents/payment_result?payment_intent=${paymentIntent.id}&redirect_status=succeeded`
      }, 1500)

    } catch (err) {
      console.error("Card payment error:", err)
      this.setStatus(`Payment failed: ${err?.message || "Unknown error"}`)
      this.cardSubmitTarget?.removeAttribute("disabled")
    }
  }

  /**
   * Builds HTTP headers for API requests
   *
   * Includes:
   *   - Content-Type: application/json
   *   - X-CSRF-Token: Rails CSRF protection token
   *   - Idempotency-Key: Client-generated UUID for request deduplication
   *
   * @returns {Object} Headers object for fetch requests
   */
  headers() {
    const token = document.querySelector("meta[name=csrf-token]")?.content
    const headers = { "Content-Type": "application/json" }
    if (token) headers["X-CSRF-Token"] = token
    if (crypto?.randomUUID) headers["Idempotency-Key"] = crypto.randomUUID()
    return headers
  }

  /**
   * Hides the Express Checkout button
   * Called when express payment methods are unavailable
   */
  hideButton() {
    if (this.hasExpressCheckoutTarget) {
      this.expressCheckoutTarget.style.display = "none"
    }
  }

  /**
   * Updates the status message displayed to the user
   * @param {string} message - Status message to display
   */
  setStatus(message) {
    if (this.hasStatusTarget) this.statusTarget.textContent = message
  }
}
