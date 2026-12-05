import { Controller } from "@hotwired/stimulus";
import { DURATION, lastValues, prefersReducedMotion } from "utils/zakat_motion";

// Counts a figure up to its value. The server renders the final, formatted
// text, so there is nothing to shift if JS never runs; the element's width is
// locked to that final text before animating, so changing digits never move
// the layout. On a frame refresh it counts from the previously shown value.
//
//   <span data-controller="zakat-count-up"
//         data-zakat-count-up-value-value="1847.24"
//         data-zakat-count-up-currency-value="USD"
//         data-zakat-count-up-key-value="hero">$1,847.24</span>
export default class extends Controller {
  static values = {
    value: Number,
    currency: String,
    decimals: { type: Number, default: 2 },
    key: String,
  };

  connect() {
    const target = this.valueValue;
    // Remembered per page visit (Turbo swaps <body> on a visit, keeps it on a
    // frame refresh): a new visit counts up from zero, a refresh counts from
    // the value shown a moment ago.
    const remembered = this.hasKeyValue
      ? lastValues.get(this.keyValue)
      : undefined;
    const previous =
      remembered?.body === document.body ? remembered.value : undefined;
    if (this.hasKeyValue)
      lastValues.set(this.keyValue, { body: document.body, value: target });

    const from = previous ?? 0;
    if (prefersReducedMotion() || from === target || !Number.isFinite(target))
      return;

    this.finalText = this.element.textContent;
    this.lockWidth();
    this.animate(from, target);
  }

  disconnect() {
    cancelAnimationFrame(this.frame);
  }

  lockWidth() {
    const { width } = this.element.getBoundingClientRect();
    this.element.style.display = "inline-block";
    this.element.style.minWidth = `${Math.ceil(width)}px`;
  }

  animate(from, to) {
    const formatter = this.formatter();
    const start = performance.now();
    const step = (now) => {
      const t = Math.min(1, (now - start) / DURATION.medium);
      const eased = 1 - (1 - t) ** 3; // ease-out cubic
      if (t < 1) {
        this.element.textContent = formatter.format(from + (to - from) * eased);
        this.frame = requestAnimationFrame(step);
      } else {
        this.element.textContent = this.finalText; // exact server formatting
      }
    };
    this.frame = requestAnimationFrame(step);
  }

  formatter() {
    const locale = document.documentElement.lang || undefined;
    const options = {
      minimumFractionDigits: this.decimalsValue,
      maximumFractionDigits: this.decimalsValue,
    };
    if (this.hasCurrencyValue && this.currencyValue) {
      return new Intl.NumberFormat(locale, {
        ...options,
        style: "currency",
        currency: this.currencyValue,
      });
    }
    return new Intl.NumberFormat(locale, options);
  }
}
