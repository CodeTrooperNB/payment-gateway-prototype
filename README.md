# Stripe Payment Integration Prototype

A Ruby on Rails application demonstrating Stripe payment integration with support for both Express Checkout (Apple Pay, Google Pay) and traditional credit card payments.

## Overview

This prototype showcases a complete payment flow using Stripe's Payment Intents API. Users can make payments through two methods:
- **Express Checkout Elements**: Apple Pay, Google Pay, or Link for one-click payments
- **Credit Card Form**: Traditional card payment using Stripe Elements

After payment, users are redirected to a result page displaying the payment status and details.

## Architecture

### Domains

**Payment Processing**: Handles payment intent creation, confirmation, and result display through the Stripe API.

### Controllers

- **`HomeController`**: Serves the landing page
- **`PaymentsController`**: Displays the payment form (`payments#new`)
- **`PaymentIntentsController`**: Manages payment intent lifecycle
  - `create`: Creates payment intent for card payments (payment_intents_controller.rb:6)
  - `create_for_express`: Creates payment intent for express checkout (payment_intents_controller.rb:46)
  - `payment_result`: Displays payment result and retrieves payment details (payment_intents_controller.rb:84)
- **`StripeWebhooksController`**: Handles Stripe webhook events

### Services

- **`StripePaymentService`**: Core payment operations wrapper
  - Creates and confirms payment intents (stripe_payment_service.rb:78, stripe_payment_service.rb:97)
  - Manages customers, payment methods, and subscriptions
  - Provides error handling with custom `StripePaymentService::Error` exception class

- **`IdempotencyKeyService`**: Prevents duplicate payment processing
  - Generates unique idempotency keys (idempotency_key_service.rb:4)
  - Stores and retrieves keys via Redis with 24-hour TTL
  - Used for request deduplication across payment API calls

### Frontend Components (Stimulus)

- **`PaymentRequestController`**: JavaScript controller managing Stripe.js integration
  - Initializes Stripe Elements for express checkout and card form (payment_request_controller.js:24, payment_request_controller.js:78)
  - Handles payment confirmation flow (payment_request_controller.js:97)
  - Manages idempotency keys via client-generated UUIDs (payment_request_controller.js:213)
  - Processes card payments with proper error handling (payment_request_controller.js:155)

### Key Features

- **Dual Payment Methods**: Express checkout and traditional card payments
- **Idempotency**: Request-level deduplication using SHA256 fingerprinting of payment parameters
- **Error Handling**: Comprehensive error handling across Stripe API calls
- **Webhook Support**: Endpoint configured for Stripe event notifications
- **Payment Result Page**: Displays detailed payment and charge information after completion

## Configuration

Set your Stripe API keys in the environment:
- `STRIPE_PUBLISHABLE_KEY`: Client-side publishable key
- `STRIPE_SECRET_KEY`: Server-side secret key

Redis connection required for idempotency key storage.

## Tests

The application includes test coverage for controllers and services:

**Run all tests:**
```bash
rails test
```

**Run specific test files:**
```bash
rails test test/controllers/payment_intents_controller_test.rb
rails test test/controllers/stripe_webhooks_controller_test.rb
rails test test/services/stripe_payment_service_test.rb
rails test test/services/idempotency_key_service_test.rb
```

**Run tests by type:**
```bash
rails test:controllers
rails test:services
```
