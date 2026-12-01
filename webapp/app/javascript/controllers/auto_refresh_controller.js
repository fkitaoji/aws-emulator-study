import { Controller } from "@hotwired/stimulus"

// <turbo-frame src="..."> を一定間隔で再読み込みする
export default class extends Controller {
  static values = { interval: { type: Number, default: 2000 } }

  connect() {
    this.timer = setInterval(() => this.element.reload(), this.intervalValue)
  }

  disconnect() {
    clearInterval(this.timer)
  }
}
