import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["status", "expressCheckout", "card", "cardSubmit"]
  static values = {
    publishableKey: String,
    amount: Number,
    currency: String,
    country: String,
    label: String
  }

  connect() {
    if (!window.Stripe || !this.publishableKeyValue) {
      this.setStatus("Stripe.js or publishable key missing")
      return
    }

    this.stripe = window.Stripe(this.publishableKeyValue)
    this.mountExpressCheckout().then()
    this.mountCard().then()
  }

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

  headers() {
    const token = document.querySelector("meta[name=csrf-token]")?.content
    const headers = { "Content-Type": "application/json" }
    if (token) headers["X-CSRF-Token"] = token
    if (crypto?.randomUUID) headers["Idempotency-Key"] = crypto.randomUUID()
    return headers
  }

  hideButton() {
    if (this.hasExpressCheckoutTarget) {
      this.expressCheckoutTarget.style.display = "none"
    }
  }

  setStatus(message) {
    if (this.hasStatusTarget) this.statusTarget.textContent = message
  }
}
