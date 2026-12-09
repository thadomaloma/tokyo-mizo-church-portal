import { Controller } from "@hotwired/stimulus"

// Light/dark switch: a toggle button whose pressed state means "dark". The
// choice is kept in this browser; until someone picks, the theme follows the
// device and keeps following it as that changes. layouts/_theme applies the
// theme before the page paints; this controller changes it afterwards and
// announces "theme:change" on window so charts can redraw in the new colours.
//
// <button data-controller="theme" data-action="theme#toggle" aria-pressed="false">
const STORAGE_KEY = "theme"

export default class extends Controller {
  connect() {
    this.media = window.matchMedia("(prefers-color-scheme: dark)")
    this.followDevice = this.followDevice.bind(this)
    this.render = this.render.bind(this)
    this.media.addEventListener("change", this.followDevice)
    window.addEventListener("theme:change", this.render)
    this.render()
  }

  disconnect() {
    this.media.removeEventListener("change", this.followDevice)
    window.removeEventListener("theme:change", this.render)
  }

  toggle() {
    const dark = !this.dark
    try { localStorage.setItem(STORAGE_KEY, dark ? "dark" : "light") } catch (error) {}
    this.apply(dark)
  }

  followDevice(event) {
    if (this.savedChoice || event.matches === this.dark) return
    this.apply(event.matches)
  }

  // Colours ease across for a moment (see .theme-switching), then motion
  // goes back to normal.
  apply(dark) {
    const root = document.documentElement
    root.classList.add("theme-switching")
    root.classList.toggle("dark", dark)
    clearTimeout(this.switching)
    this.switching = setTimeout(() => root.classList.remove("theme-switching"), 300)
    window.dispatchEvent(new CustomEvent("theme:change", { detail: { dark } }))
  }

  render() {
    this.element.setAttribute("aria-pressed", String(this.dark))
    this.element.title = this.dark ? "Switch to light theme" : "Switch to dark theme"
  }

  get dark() {
    return document.documentElement.classList.contains("dark")
  }

  get savedChoice() {
    try { return localStorage.getItem(STORAGE_KEY) } catch (error) { return null }
  }
}
