import { Controller } from "@hotwired/stimulus";
import {
  SPRING,
  SPRING_SOFT,
  dialogEntrance,
  loadMotion,
  payDialogSize,
  prefersReducedMotion,
} from "utils/zakat_motion";

// The pay wizard in app/views/zakat/payments/new.html.erb: amount → date →
// review. Steps switch on the client, so values survive going back; each
// step is checked before moving on, and the form is sent only from review.
//
// Animation (Motion, motion.dev): the dialog springs in, steps slide in the
// direction of travel while the old one slides out, the progress bar fills,
// and errors give a short shake. All steps share one grid cell, so none of
// this changes the dialog's size.
//
// On the review step an accounts panel opens beside the dialog (the pair
// slides left to stay centred). Its switches leave accounts out or count
// them again; each answer carries the new totals, and the amounts here
// follow.
export default class extends Controller {
  static targets = [
    "form",
    "step",
    "indicator",
    "indicatorFill",
    "announcer",
    "error",
    "choice",
    "otherField",
    "other",
    "amount",
    "date",
    "note",
    "reviewAmount",
    "reviewDate",
    "reviewNote",
    "reviewLeft",
    "reviewExtra",
    "cancel",
    "back",
    "next",
    "submit",
    "leftText",
    "side",
    "sideToggle",
    "accountsData",
  ];

  static values = { remaining: Number, currency: String, today: String };

  connect() {
    this.index = 0;
    this.busy = false;
    this.money = new Intl.NumberFormat(
      document.documentElement.lang || undefined,
      {
        style: "currency",
        currency: this.currencyValue,
      },
    );
    // Coming back with server errors on a custom amount: show that field.
    if (
      this.otherTarget.value &&
      this.otherFieldTarget.classList.contains("invisible")
    )
      this.selectOther();
    this.renderControls();

    const panel = this.panel();
    if (panel && !prefersReducedMotion()) panel.style.opacity = "0";
    dialogEntrance(panel, this.items(this.stepTargets[0]));
  }

  // ---- actions -------------------------------------------------------
  choose() {
    const other = this.selected()?.value === "other";
    this.hideErrors();
    this.reveal(this.otherFieldTarget, other);
    if (other) this.otherTarget.focus();
  }

  next() {
    if (this.busy || !this.valid()) return;
    if (this.index + 1 === this.stepTargets.length - 1) this.fillReview();
    this.go(this.index + 1);
  }

  back() {
    if (this.busy) return;
    this.hideErrors();
    this.go(this.index - 1);
  }

  // Enter moves forward instead of submitting early.
  enter(event) {
    if (event.target.tagName === "BUTTON" || this.isReview()) return;
    event.preventDefault();
    this.next();
  }

  submit(event) {
    if (this.isReview()) {
      this.submitTarget.disabled = true;
      payDialogSize.height = this.panel()?.offsetHeight ?? null;
      return;
    }
    event.preventDefault();
    this.next();
  }

  // ---- steps ---------------------------------------------------------
  async go(to) {
    if (to < 0 || to >= this.stepTargets.length || to === this.index) return;
    const direction = to > this.index ? 1 : -1;
    const from = this.stepTargets[this.index];
    const into = this.stepTargets[to];
    this.index = to;
    this.busy = true;

    this.show(into, true);
    this.renderControls();
    this.focusStep(into);
    if (this.isReview() && this.wide()) this.openSide();
    else if (!this.isReview()) this.closeSide();

    const motion = prefersReducedMotion() ? null : await loadMotion();
    if (motion) {
      const { animate, stagger } = motion;
      const leaving = animate(
        from,
        { opacity: [1, 0], x: [0, -28 * direction] },
        { duration: 0.16, ease: [0.4, 0, 1, 1] },
      );
      animate(into, { opacity: [0, 1], x: [28 * direction, 0] }, SPRING);
      animate(
        this.items(into),
        { opacity: [0, 1], y: [6, 0] },
        { ...SPRING_SOFT, delay: stagger(0.035, { startDelay: 0.05 }) },
      );
      await leaving;
    }
    this.show(from, false);
    from.style.transform = "";
    from.style.opacity = "";
    this.busy = false;
  }

  valid() {
    this.hideErrors();
    if (this.index === 0) {
      const amount = this.chosenAmount();
      if (!(amount > 0)) return this.fail(this.otherTarget);
      this.amountTarget.value = amount.toFixed(2);
    }
    if (this.index === 1) {
      const date = this.dateTarget.value;
      if (!date || date > this.todayValue) return this.fail(this.dateTarget);
    }
    return true;
  }

  fail(field) {
    const error = this.errorTargets.find(
      (el) => Number(el.dataset.stepError) === this.index,
    );
    if (error) this.reveal(error, true);
    field.setAttribute("aria-invalid", "true");
    field.focus();
    this.shake(field);
    return false;
  }

  hideErrors() {
    for (const el of this.errorTargets) this.setVisible(el, false);
    this.otherTarget.removeAttribute("aria-invalid");
    this.dateTarget.removeAttribute("aria-invalid");
  }

  fillReview() {
    const amount = Number(this.amountTarget.value);
    const left = Math.max(this.remainingValue - amount, 0);
    const extra = Math.max(amount - this.remainingValue, 0);
    const note = this.noteTarget.value.trim();

    this.reviewAmountTarget.textContent = this.money.format(amount);
    this.reviewDateTarget.textContent = this.formatDate(this.dateTarget.value);
    this.reviewNoteTarget.textContent = note || "—";
    this.reviewLeftTarget.textContent = this.money.format(left);
    this.reviewExtraTarget.textContent =
      this.reviewExtraTarget.dataset.template.replace(
        "__AMOUNT__",
        this.money.format(extra),
      );
    this.setVisible(this.reviewExtraTarget, extra > 0);
    this.submitTarget.dataset.baseLabel ||= this.submitTarget
      .querySelector("span")
      .textContent.trim();
    this.label(
      this.submitTarget,
      `${this.submitTarget.dataset.baseLabel} ${this.money.format(amount)}`,
    );
    // Nothing to record (e.g. every account left out and "Full amount" chosen).
    this.submitTarget.disabled = !(amount > 0);
  }

  // Buttons, progress bar and the screen-reader announcement for the step.
  renderControls() {
    this.indicatorTargets.forEach((item, i) => {
      item.dataset.state =
        i < this.index ? "done" : i === this.index ? "current" : "upcoming";
      if (i === this.index) item.setAttribute("aria-current", "step");
      else item.removeAttribute("aria-current");
    });
    this.fillProgress();

    const first = this.index === 0;
    this.cancelTarget.hidden = !first;
    this.backTarget.hidden = first;
    this.nextTarget.hidden = this.isReview();
    this.submitTarget.hidden = !this.isReview();
    const labels = JSON.parse(this.nextTarget.dataset.labels || "[]");
    if (labels[this.index]) this.label(this.nextTarget, labels[this.index]);

    const heading = this.stepTargets[this.index].querySelector("h3");
    this.announcerTarget.textContent = heading?.textContent.trim() || "";
  }

  async fillProgress() {
    const motion = prefersReducedMotion() ? null : await loadMotion();
    this.indicatorFillTargets.forEach((fill, i) => {
      const scale = i <= this.index ? 1 : 0;
      if (motion) motion.animate(fill, { scaleX: scale }, SPRING_SOFT);
      else fill.style.transform = `scaleX(${scale})`;
    });
  }

  focusStep(step) {
    const field = step.querySelector("input:not([type=hidden]), textarea");
    const heading = step.querySelector("h3");
    (this.isReview() || !field ? heading : field)?.focus({
      preventScroll: true,
    });
  }

  // ---- animation helpers --------------------------------------------
  // A step is shown or hidden without leaving the shared grid cell, so its
  // space (and the dialog's size) never changes.
  show(step, visible) {
    this.setVisible(step, visible);
    step.inert = !visible;
  }

  setVisible(el, visible) {
    el.classList.toggle("invisible", !visible);
    el.setAttribute("aria-hidden", String(!visible));
  }

  // Shows an element in its reserved space with a short rise, or hides it.
  async reveal(el, visible) {
    this.setVisible(el, visible);
    if (el === this.otherFieldTarget) el.inert = !visible;
    if (!visible) return;
    const motion = prefersReducedMotion() ? null : await loadMotion();
    motion?.animate(el, { opacity: [0, 1], y: [-4, 0] }, SPRING_SOFT);
  }

  async shake(el) {
    const motion = prefersReducedMotion() ? null : await loadMotion();
    motion?.animate(
      el,
      { x: [0, -6, 6, -4, 4, 0] },
      { duration: 0.35, ease: "easeOut" },
    );
  }

  items(step) {
    return [...step.querySelectorAll("[data-animate-item]")];
  }

  // ---- accounts panel -----------------------------------------------
  toggleSide() {
    if (this.sideOpen) this.closeSide();
    else this.openSide();
  }

  async openSide() {
    if (!this.hasSideTarget || this.sideOpen) return;
    this.sideOpen = true;
    const side = this.sideTarget;
    this.show(side, true);
    this.setExpanded(true);
    // Beside the dialog, the pair moves left by half the panel to stay centred.
    const shift = this.wide() ? -(side.offsetWidth + 12) / 2 : 0;

    const motion = prefersReducedMotion() ? null : await loadMotion();
    if (!motion) {
      this.panel().style.transform = `translateX(${shift}px)`;
      return;
    }
    motion.animate(this.panel(), { x: shift }, SPRING);
    motion.animate(
      side,
      this.wide()
        ? { opacity: [0, 1], x: [-24, 0], scale: [0.98, 1] }
        : { opacity: [0, 1], y: [12, 0] },
      SPRING,
    );
    this.animateRows(motion, 0.1);
  }

  async closeSide() {
    if (!this.hasSideTarget || !this.sideOpen) return;
    this.sideOpen = false;
    const side = this.sideTarget;
    side.inert = true;
    this.setExpanded(false);

    const motion = prefersReducedMotion() ? null : await loadMotion();
    if (motion) {
      motion.animate(this.panel(), { x: 0 }, SPRING);
      await motion.animate(
        side,
        { opacity: 0, x: this.wide() ? -16 : 0 },
        { duration: 0.15, ease: [0.4, 0, 1, 1] },
      );
    } else {
      this.panel().style.transform = "";
    }
    if (this.sideOpen) return; // reopened meanwhile
    this.setVisible(side, false);
    side.style.opacity = "";
    side.style.transform = "";
  }

  // Clicking an investment or crypto account drops down its holdings.
  async expand(event) {
    const button = event.currentTarget;
    const id = button.dataset.accountId;
    const list = this.sideTarget.querySelector(`[data-holdings-for="${id}"]`);
    if (!list) return;
    this.expanded ??= new Set();
    const open = list.hidden;
    if (open) this.expanded.add(id);
    else this.expanded.delete(id);
    button.setAttribute("aria-expanded", String(open));

    const motion = prefersReducedMotion() ? null : await loadMotion();
    if (open) {
      list.hidden = false;
      if (!motion) return;
      const height = list.scrollHeight;
      await motion.animate(
        list,
        { height: [0, height], opacity: [0, 1] },
        SPRING_SOFT,
      );
      list.style.height = "";
    } else {
      if (motion)
        await motion.animate(
          list,
          { height: [list.scrollHeight, 0], opacity: [1, 0] },
          { duration: 0.18, ease: [0.4, 0, 1, 1] },
        );
      if (!this.expanded.has(id)) list.hidden = true; // not reopened meanwhile
      list.style.height = "";
      list.style.opacity = "";
    }
  }

  // After a switch the panel is redrawn: keep the same accounts open.
  restoreExpanded() {
    for (const id of this.expanded ?? []) {
      const list = this.sideTarget.querySelector(`[data-holdings-for="${id}"]`);
      const button = this.sideTarget.querySelector(
        `button[data-account-id="${id}"]`,
      );
      if (!list || !button) {
        this.expanded.delete(id);
        continue;
      }
      list.hidden = false;
      button.setAttribute("aria-expanded", "true");
    }
  }

  // Each answer from the panel (first load, then after every switch).
  async accountsDataTargetConnected(data) {
    this.restoreExpanded();
    const motion = prefersReducedMotion() ? null : await loadMotion();
    if (!this.accountsLoaded) {
      this.accountsLoaded = true;
      if (this.sideOpen && motion) this.animateRows(motion, 0);
      return;
    }

    this.remainingValue = Number(data.dataset.remaining);
    const remaining = this.money.format(this.remainingValue);
    const total = this.money.format(Number(data.dataset.total));
    // The page behind shows the old figures until it reloads.
    const dialog = this.application.getControllerForElementAndIdentifier(
      this.element,
      "DS--dialog",
    );
    if (dialog) dialog.reloadOnCloseValue = true;

    // Step 1, for when the user goes back.
    this.leftTextTarget.textContent = this.leftTextTarget.dataset.template
      .replace("__REMAINING__", remaining)
      .replace("__TOTAL__", total);
    const full = this.choiceTargets.find((choice) => choice.value === "full");
    if (full) {
      full.dataset.amount = this.remainingValue.toFixed(2);
      const label = full
        .closest("[data-choice-row]")
        ?.querySelector("[data-choice-amount]");
      if (label) label.textContent = remaining;
    }
    // "Due now only" was worked out from the old accounts: drop it.
    const dueNow = this.choiceTargets.find(
      (choice) => choice.value === "due_now",
    );
    if (dueNow) {
      if (dueNow.checked && full) full.checked = true;
      dueNow.closest("[data-choice-row]")?.remove();
    }

    if (this.selected()?.value === "full")
      this.amountTarget.value = this.remainingValue.toFixed(2);
    if (this.isReview()) {
      this.fillReview();
      motion?.animate(
        [this.reviewAmountTarget, this.reviewLeftTarget],
        { opacity: [0.3, 1], y: [-3, 0] },
        SPRING_SOFT,
      );
    }
  }

  animateRows(motion, startDelay) {
    const rows = this.items(this.sideTarget);
    if (rows.length === 0) return;
    motion.animate(
      rows,
      { opacity: [0, 1], y: [6, 0] },
      { ...SPRING_SOFT, delay: motion.stagger(0.03, { startDelay }) },
    );
  }

  setExpanded(open) {
    for (const button of this.sideToggleTargets)
      button.setAttribute("aria-expanded", String(open));
  }

  wide() {
    return window.matchMedia("(min-width: 1024px)").matches;
  }

  // ---- helpers -------------------------------------------------------
  panel() {
    return this.element.querySelector("[data-ds--dialog-target='content']");
  }

  isReview() {
    return this.index === this.stepTargets.length - 1;
  }

  selected() {
    return this.choiceTargets.find((choice) => choice.checked);
  }

  selectOther() {
    const other = this.choiceTargets.find((choice) => choice.value === "other");
    if (other) other.checked = true;
    this.setVisible(this.otherFieldTarget, true);
    this.otherFieldTarget.inert = false;
  }

  chosenAmount() {
    const choice = this.selected();
    if (!choice) return Number.NaN;
    return choice.value === "other"
      ? Number.parseFloat(this.otherTarget.value)
      : Number.parseFloat(choice.dataset.amount);
  }

  label(button, text) {
    const span = button.querySelector("span");
    if (span) span.textContent = text;
  }

  formatDate(iso) {
    const [y, m, d] = iso.split("-").map(Number);
    return new Date(y, m - 1, d).toLocaleDateString(
      document.documentElement.lang || undefined,
      { dateStyle: "long" },
    );
  }
}
