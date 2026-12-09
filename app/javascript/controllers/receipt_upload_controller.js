import { Controller } from "@hotwired/stimulus"

// Receipt photos straight from a phone camera are several megabytes. Before
// the form is sent, each large JPEG or PNG is redrawn at most 2000 px on its
// longest side as a JPEG, which keeps the writing readable at a fraction of
// the size. PDFs, HEIC and anything the browser can't draw go up unchanged.
const LONGEST_SIDE = 2000
const SHRINK_ABOVE = 1_500_000

export default class extends Controller {
  static targets = ["input", "status"]

  async prepare() {
    const files = Array.from(this.inputTarget.files)
    if (files.length === 0) return

    this.statusTarget.textContent = "Preparing…"
    const prepared = await Promise.all(files.map((file) => this.shrink(file)))
    const transfer = new DataTransfer()
    prepared.forEach((file) => transfer.items.add(file))
    this.inputTarget.files = transfer.files

    const total = prepared.reduce((sum, file) => sum + file.size, 0)
    this.statusTarget.textContent = `${prepared.length} ${prepared.length === 1 ? "file" : "files"} ready (${(total / 1_000_000).toFixed(1)} MB).`
  }

  async shrink(file) {
    if (!["image/jpeg", "image/png"].includes(file.type) || file.size <= SHRINK_ABOVE) return file

    try {
      const bitmap = await createImageBitmap(file)
      const scale = Math.min(1, LONGEST_SIDE / Math.max(bitmap.width, bitmap.height))
      const canvas = document.createElement("canvas")
      canvas.width = Math.round(bitmap.width * scale)
      canvas.height = Math.round(bitmap.height * scale)
      canvas.getContext("2d").drawImage(bitmap, 0, 0, canvas.width, canvas.height)
      const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/jpeg", 0.82))
      if (!blob || blob.size >= file.size) return file

      return new File([ blob ], file.name.replace(/\.\w+$/, "") + ".jpg", { type: "image/jpeg", lastModified: file.lastModified })
    } catch {
      return file
    }
  }
}
