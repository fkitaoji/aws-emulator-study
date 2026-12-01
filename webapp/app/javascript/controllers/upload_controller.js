import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// ブラウザから S3 へ presigned PUT URL で直接アップロードする
export default class extends Controller {
  static targets = ["file", "button", "log"]
  static values = { presignUrl: String, createUrl: String }

  async submit(event) {
    event.preventDefault()
    const file = this.fileTarget.files[0]
    if (!file) return

    this.buttonTarget.disabled = true
    this.logTarget.innerHTML = ""
    try {
      // 1. Rails に presigned PUT URL を発行してもらう
      this.log(`presigned URL を要求: ${file.name} (${file.type || "application/octet-stream"}, ${file.size} bytes)`)
      const presign = await this.postJSON(this.presignUrlValue, {
        filename: file.name,
        content_type: file.type || "application/octet-stream",
        byte_size: file.size,
      })
      this.log(`発行された URL: ${presign.url.split("?")[0]}?X-Amz-...`)

      // 2. S3 へ直接 PUT（Rails を経由しない）。Content-Type は署名に含まれているので同じ値を送る
      const put = await fetch(presign.url, { method: "PUT", headers: presign.headers, body: file })
      if (!put.ok) throw new Error(`S3 への PUT が失敗: ${put.status} ${await put.text()}`)
      this.log(`S3 へ PUT 完了: ${put.status}`)

      // 3. Rails に完了を通知 → DB に記録
      const created = await this.postJSON(this.createUrlValue, { key: presign.key, filename: file.name })
      this.log("Rails に記録しました")
      Turbo.visit(created.location)
    } catch (e) {
      this.log(`エラー: ${e.message}`, true)
    } finally {
      this.buttonTarget.disabled = false
    }
  }

  async postJSON(url, body) {
    const res = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name=csrf-token]").content,
      },
      body: JSON.stringify(body),
    })
    const json = await res.json().catch(() => ({}))
    if (!res.ok) throw new Error(json.error || `${url} が ${res.status} を返しました`)
    return json
  }

  log(message, error = false) {
    const li = document.createElement("li")
    li.textContent = message
    if (error) li.className = "error"
    this.logTarget.appendChild(li)
  }
}
