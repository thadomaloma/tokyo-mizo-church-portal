import { Controller } from "@hotwired/stimulus"

// The Income / Expense / Transfer tabs on a new entry: each opens the form
// for that type, carrying the amount, date, note and account typed so far,
// so switching never loses them.
const CARRIED = ["amount", "transaction_date", "description", "payment_location"]

export default class extends Controller {
  switch(event) {
    const url = new URL(event.currentTarget.href, window.location.href)
    CARRIED.forEach((name) => {
      const field = this.element.elements[`finance_transaction[${name}]`]
      if (field?.value) url.searchParams.set(name, field.value)
    })

    event.preventDefault()
    if (window.Turbo) window.Turbo.visit(url.toString())
    else window.location.assign(url.toString())
  }
}
