import { Controller } from "@hotwired/stimulus";
import {
  SPRING,
  dialogEntrance,
  loadMotion,
  payDialogSize,
  prefersReducedMotion,
} from "utils/zakat_motion";

// The pay wizard's last step (app/views/zakat/payments/created.html.erb):
// the dialog springs in like the wizard did, and the check mark pops.
export default class extends Controller {
  static targets = ["check"];

  async connect() {
    const panel = this.element.querySelector(
      "[data-ds--dialog-target='content']",
    );
    const reduced = prefersReducedMotion();
    // Same size as the wizard it replaces.
    if (panel && payDialogSize.height)
      panel.style.minHeight = `${payDialogSize.height}px`;
    if (panel && !reduced) panel.style.opacity = "0";
    if (this.hasCheckTarget && !reduced)
      this.checkTarget.style.transform = "scale(0)";
    dialogEntrance(panel, [
      ...this.element.querySelectorAll("[data-animate-item]"),
    ]);

    const motion = reduced ? null : await loadMotion();
    if (!this.hasCheckTarget) return;
    if (!motion) {
      this.checkTarget.style.transform = "";
      return;
    }
    motion.animate(
      this.checkTarget,
      { scale: [0, 1] },
      { ...SPRING, stiffness: 520, damping: 22, delay: 0.08 },
    );
  }
}
