import { Controller } from "@hotwired/stimulus";

// The "Take off / Add" switch of the adjustment form: marks the chosen
// segment and sends its value as `direction`.
export default class extends Controller {
  static targets = ["direction", "segment"];

  choose({ currentTarget, params: { value } }) {
    this.directionTarget.value = value;
    for (const segment of this.segmentTargets) {
      const active = segment === currentTarget;
      segment.classList.toggle("segmented-control__segment--active", active);
      segment.setAttribute("aria-pressed", String(active));
    }
  }
}
