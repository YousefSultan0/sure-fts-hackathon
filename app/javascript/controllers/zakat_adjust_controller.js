import { Controller } from "@hotwired/stimulus";
import {
  SPRING_SOFT,
  loadMotion,
  prefersReducedMotion,
} from "utils/zakat_motion";

// Opens and closes the add / take-off form under an account row of "What
// counts" (app/views/zakat/_adjustment_form.html.erb). The pencil and the
// form's Cancel both call toggle with the account's id.
export default class extends Controller {
  static targets = ["panel"];

  async toggle({ params: { key } }) {
    const panel = this.panelTargets.find((el) => el.dataset.key === key);
    if (!panel) return;
    const open = panel.hidden;
    for (const button of this.element.querySelectorAll(
      `button[aria-controls="zakat_adjust_${key}"]`,
    )) {
      button.setAttribute("aria-expanded", String(open));
    }

    const motion = prefersReducedMotion() ? null : await loadMotion();
    if (open) {
      panel.hidden = false;
      panel.querySelector("input[name=amount]")?.focus({ preventScroll: true });
      if (motion)
        await motion.animate(
          panel,
          { opacity: [0, 1], y: [-4, 0] },
          SPRING_SOFT,
        );
    } else {
      if (motion)
        await motion.animate(panel, { opacity: [1, 0] }, { duration: 0.15 });
      panel.hidden = true;
      panel.style.opacity = "";
      panel.style.transform = "";
    }
  }
}
