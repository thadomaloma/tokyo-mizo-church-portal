import { Controller } from "@hotwired/stimulus"

// Live totals on the budget form: expected income, planned expenses and the
// surplus or deficit between them, so the plan can be balanced as it is typed.
export default class extends Controller {
  static targets = ["income", "expense", "incomeTotal", "expenseTotal", "net", "netLabel"]

  connect() {
    this.update()
  }

  update() {
    const income = this.sum(this.incomeTargets)
    const expense = this.sum(this.expenseTargets)
    const net = income - expense

    this.incomeTotalTarget.textContent = this.yen(income)
    this.expenseTotalTarget.textContent = this.yen(expense)
    this.netLabelTarget.textContent = net < 0 ? "Deficit" : "Surplus"
    this.netTarget.textContent = this.yen(Math.abs(net))
    this.netTarget.classList.toggle("money-out", net < 0)
  }

  sum(inputs) {
    return inputs.reduce((total, input) => {
      const value = parseInt(input.value.replace(/,/g, ""), 10)
      return total + (Number.isFinite(value) && value > 0 ? value : 0)
    }, 0)
  }

  yen(amount) {
    return `¥${amount.toLocaleString("en-US")}`
  }
}
