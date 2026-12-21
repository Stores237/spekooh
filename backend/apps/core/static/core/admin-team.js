/* Keeps an open team chart current: asks for it again every 15 seconds while
   the tab is visible, and at once when you come back to it. */
(() => {
  const root = document.querySelector("[data-sp-team]");
  if (!root) return;
  const body = root.querySelector("[data-sp-team-body]");
  const status = root.querySelector("[data-sp-team-status]");
  const idle = status.textContent;
  let last = null;
  let busy = false;

  const places = () => new Map([...body.querySelectorAll("[data-sp-person]")].map((el) => {
    const role = el.closest("[data-sp-role]").dataset.spRole;
    return [`${el.dataset.spPerson}|${role}`, { el, role, name: el.querySelector("b").textContent }];
  }));

  async function refresh() {
    if (document.hidden || busy) return;
    busy = true;
    try {
      const response = await fetch(root.dataset.spTeam, { credentials: "same-origin" });
      // Signed out or no longer allowed: the login page is not a chart.
      if (response.redirected || !response.ok) throw new Error(response.status);
      const html = await response.text();
      root.classList.remove("is-offline");
      if (last !== null && html === last) {
        if (status.dataset.offline) status.textContent = idle;
      } else {
        const before = places();
        const first = last === null;
        const focused = body.contains(document.activeElement) ? document.activeElement.getAttribute("href") : null;
        last = html;
        body.innerHTML = html;
        if (focused) [...body.querySelectorAll("a")].find((a) => a.getAttribute("href") === focused)?.focus();
        const moved = [...places()].filter(([key]) => !before.has(key)).map(([, place]) => place);
        moved.forEach(({ el }) => el.classList.add("is-new"));
        if (moved.length) {
          status.textContent = `Just updated: ${moved.map((m) => (m.role === "No role yet" ? `${m.name} has no role` : `${m.name} is now ${m.role}`)).join(", ")}`;
        } else {
          status.textContent = first ? idle : "Just updated";
        }
      }
      delete status.dataset.offline;
    } catch {
      root.classList.add("is-offline");
      status.dataset.offline = "1";
      status.textContent = "Can't update right now. Reload the page if this stays.";
    } finally {
      busy = false;
    }
  }

  setInterval(refresh, 15000);
  document.addEventListener("visibilitychange", refresh);
  // Back button after changing a role: the browser may show the old page.
  window.addEventListener("pageshow", refresh);
})();
