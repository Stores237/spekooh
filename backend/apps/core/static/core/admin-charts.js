/* Column charts on the admin home and analysis pages (Chart.js ships with
   Unfold). One measure and one colour per chart: the category's own, read
   from CSS so light and dark each get their chosen shade. */
(() => {
  const css = (el, name) => getComputedStyle(el).getPropertyValue(name).trim();
  const short = new Intl.NumberFormat("en", { notation: "compact" });
  const full = new Intl.NumberFormat("en");
  const charts = new Map();

  function draw(canvas) {
    charts.get(canvas)?.destroy();
    const { labels, values, unit } = JSON.parse(document.getElementById(canvas.dataset.spChart).textContent);
    const ink = css(canvas, "--sp-ink-soft");
    const font = { family: "'Plus Jakarta Sans', sans-serif", size: 11 };
    charts.set(canvas, new Chart(canvas, {
      type: "bar",
      data: {
        labels,
        datasets: [{
          data: values,
          backgroundColor: css(canvas, "--sp-strong"),
          borderRadius: { topLeft: 4, topRight: 4 },
          maxBarThickness: 24,
          categoryPercentage: 0.85,
          barPercentage: 0.9,
        }],
      },
      options: {
        animation: false,
        responsive: true,
        maintainAspectRatio: false,
        interaction: { mode: "index", intersect: false },
        plugins: {
          legend: { display: false },
          tooltip: {
            displayColors: false,
            titleFont: font,
            bodyFont: { ...font, size: 13, weight: "bold" },
            callbacks: { label: (c) => full.format(c.parsed.y) + (unit ? ` ${unit}` : "") },
          },
        },
        scales: {
          x: { grid: { display: false }, border: { color: css(canvas, "--sp-line") }, ticks: { color: ink, font, maxRotation: 0, autoSkipPadding: 14 } },
          y: {
            beginAtZero: true,
            border: { display: false },
            grid: { color: css(canvas, "--sp-line") },
            ticks: { color: ink, font, precision: 0, maxTicksLimit: 5, callback: (v) => (v >= 10000 ? short.format(v) : full.format(v)) },
          },
        },
      },
    }));
  }

  const drawAll = () => document.querySelectorAll("canvas[data-sp-chart]").forEach(draw);
  drawAll();
  // The theme switch changes <html class>: redraw with that theme's colours.
  new MutationObserver(drawAll).observe(document.documentElement, { attributes: true, attributeFilter: ["class"] });

  const find = document.querySelector("[data-sp-find]");
  find?.addEventListener("input", () => {
    const words = find.value.toLowerCase().split(/\s+/).filter(Boolean);
    let shown = 0;
    document.querySelectorAll("[data-sp-section]").forEach((section) => {
      const title = section.querySelector("h3").textContent.toLowerCase();
      let here = 0;
      section.querySelectorAll(".sp-link").forEach((link) => {
        const text = `${title} ${link.textContent.toLowerCase()}`;
        link.hidden = !words.every((w) => text.includes(w));
        here += !link.hidden;
      });
      section.hidden = !here;
      shown += here;
    });
    document.querySelector("[data-sp-none]").hidden = shown > 0;
  });
})();
