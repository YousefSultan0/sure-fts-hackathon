import { Controller } from "@hotwired/stimulus";
import { DURATION, EASE_OUT, prefersReducedMotion } from "utils/zakat_motion";

// Smooth height for a native <details>: it still opens and closes without JS
// (and keeps its keyboard and screen-reader behaviour); with JS the content
// grows and shrinks instead of jumping. Only the content's own height
// changes, so nothing else on the page moves abruptly.
//
//   <details data-controller="zakat-disclosure">
//     <summary data-action="click->zakat-disclosure#toggle">…</summary>
//     <div data-zakat-disclosure-target="content">…</div>
//   </details>
export default class extends Controller {
  static targets = ["content"];

  toggle(event) {
    if (prefersReducedMotion() || !this.hasContentTarget) return;
    // Clicks on controls inside the summary (e.g. a "?" button) keep their
    // own behaviour and don't toggle the section.
    if (event.target.closest("button, a, input, select")) return;

    event.preventDefault();
    this.animation?.cancel();
    this.element.open ? this.close() : this.open();
  }

  open() {
    this.element.open = true;
    const full = this.measure();
    this.run([this.collapsed(), full]);
  }

  close() {
    const full = this.measure();
    this.run([full, this.collapsed()], () => {
      this.element.open = false;
    });
  }

  // Height includes padding (border-box), so padding collapses with it and
  // the section ends exactly at zero instead of snapping the last pixels.
  measure() {
    const style = getComputedStyle(this.contentTarget);
    return {
      height: `${this.contentTarget.getBoundingClientRect().height}px`,
      paddingTop: style.paddingTop,
      paddingBottom: style.paddingBottom,
      opacity: 1,
    };
  }

  collapsed() {
    return {
      height: "0px",
      paddingTop: "0px",
      paddingBottom: "0px",
      opacity: 0,
    };
  }

  run(keyframes, onFinish) {
    const content = this.contentTarget;
    content.style.overflow = "hidden";
    content.style.boxSizing = "border-box";
    this.animation = content.animate(keyframes, {
      duration: DURATION.short,
      easing: EASE_OUT,
    });
    this.animation.onfinish = () => {
      content.style.overflow = "";
      this.animation = null;
      onFinish?.();
    };
  }
}
