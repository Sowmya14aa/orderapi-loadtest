const USER_COUNTS = ["5", "50", "100"];

const METRIC_META = {
  avg_ms: { label: "Average Response Time", unit: "ms", lowerIsBetter: true },
  p50_ms: { label: "Median (p50) Latency", unit: "ms", lowerIsBetter: true },
  p95_ms: { label: "p95 Latency", unit: "ms", lowerIsBetter: true },
  p99_ms: { label: "p99 Latency", unit: "ms", lowerIsBetter: true },
  max_ms: { label: "Max Latency", unit: "ms", lowerIsBetter: true },
  rps:    { label: "Throughput", unit: "RPS", lowerIsBetter: false }
};

let summaryData = null;
let selectedUsers = "5";
let selectedMetric = "avg_ms";
let simTimer = null;

function formatNum(val, unit) {
  if (unit === "RPS") return `${val.toFixed(2)} RPS`;
  if (val >= 100) return `${val.toFixed(1)} ms`;
  return `${val.toFixed(2)} ms`;
}

function getChangeBadge(metricKey, beforeVal, afterVal) {
  if (metricKey === "rps") {
    const mult = beforeVal > 0 ? afterVal / beforeVal : 0;
    const pct = beforeVal > 0 ? ((afterVal - beforeVal) / beforeVal) * 100 : 0;
    return {
      text: `${mult.toFixed(2)}x (${pct >= 0 ? "+" : ""}${pct.toFixed(1)}%)`,
      good: afterVal >= beforeVal
    };
  }
  const pct = beforeVal > 0 ? ((beforeVal - afterVal) / beforeVal) * 100 : 0;
  return {
    text: pct >= 0 ? `${pct.toFixed(1)}% faster` : `${Math.abs(pct).toFixed(1)}% slower`,
    good: pct >= 0
  };
}

function renderKPIs() {
  const b = summaryData.before[selectedUsers];
  const a = summaryData.after[selectedUsers];

  const cards = [
    { key: "avg_ms", label: "Average Latency", bVal: b.avg_ms, aVal: a.avg_ms, unit: "ms" },
    { key: "p50_ms", label: "Median (p50) Latency", bVal: b.p50_ms, aVal: a.p50_ms, unit: "ms" },
    { key: "p95_ms", label: "p95 Latency", bVal: b.p95_ms, aVal: a.p95_ms, unit: "ms" },
    { key: "rps", label: "Throughput", bVal: b.rps, aVal: a.rps, unit: "RPS" },
    { key: "max_ms", label: "Worst-Case (Max)", bVal: b.max_ms, aVal: a.max_ms, unit: "ms" }
  ];

  const grid = document.getElementById("kpi-grid");
  const kpiHtml = cards.map(c => {
    const badge = getChangeBadge(c.key, c.bVal, c.aVal);
    return `
      <div class="kpi-card">
        <div class="kpi-label">${c.label}</div>
        <div class="kpi-compare">
          <span class="kpi-before">${formatNum(c.bVal, c.unit)}</span>
          <span class="kpi-arrow">&rarr;</span>
          <span class="kpi-after">${formatNum(c.aVal, c.unit)}</span>
        </div>
        <span class="kpi-delta ${badge.good ? "delta-good" : "delta-warn"}">${badge.text}</span>
      </div>`;
  }).join("");

  const errorCard = `
    <div class="kpi-card">
      <div class="kpi-label">Reliability &amp; Volume</div>
      <div class="kpi-compare">
        <span class="kpi-after">${a.error_pct.toFixed(2)}% errors</span>
      </div>
      <span class="kpi-delta delta-good">${b.samples.toLocaleString()} &rarr; ${a.samples.toLocaleString()} requests</span>
    </div>`;

  grid.innerHTML = kpiHtml + errorCard;

  const box = document.getElementById("insight-box");
  if (selectedUsers === "5") {
    box.className = "callout";
    box.innerHTML = `<strong>5 Users Takeaway:</strong> Without an index, every request scanned all 10,000 rows (${b.avg_ms} ms avg). Adding one composite index dropped latency to <strong>${a.avg_ms} ms</strong> and increased throughput <strong>${(a.rps / b.rps).toFixed(2)}&times;</strong> to <strong>${a.rps.toLocaleString()} RPS</strong>.`;
  } else if (selectedUsers === "50") {
    box.className = "callout";
    box.innerHTML = `<strong>50 Users Takeaway:</strong> Under heavy load, p95 latency fell from <strong>${b.p95_ms} ms</strong> to <strong>${a.p95_ms} ms</strong> (<strong>93.2% faster</strong>) while throughput peaked at <strong>${a.rps.toLocaleString()} RPS</strong> with <strong>0 errors</strong> across ${a.samples.toLocaleString()} requests.`;
  } else {
    box.className = "callout callout-warn";
    box.innerHTML = `<strong>100 Users Takeaway (Real Bottleneck Shifting):</strong> With 100 zero-think-time users running on one laptop (JMeter + Spring Boot + HikariCP pool of 20 + MySQL 8 sharing CPU), the SQL index still cut median (<code>p50</code>) latency from <strong>${b.p50_ms} ms &rarr; ${a.p50_ms} ms</strong> and worst-case max from <strong>${b.max_ms.toLocaleString()} ms &rarr; ${a.max_ms.toLocaleString()} ms</strong>, while mid-run CPU contention spiked <code>p95</code> to <strong>${a.p95_ms} ms</strong> (recovering to 2,593 req/s at 5.4 ms avg in the final second).`;
  }
}

function renderChart() {
  const meta = METRIC_META[selectedMetric];
  document.getElementById("chart-title").textContent = `${meta.label} (${meta.unit})`;
  document.getElementById("chart-subtitle").textContent = meta.lowerIsBetter
    ? "Lower is better — exact JMeter measurements across 5, 50, and 100 concurrent users."
    : "Higher is better — exact JMeter requests/sec across 5, 50, and 100 concurrent users.";

  const beforeVals = USER_COUNTS.map(u => summaryData.before[u][selectedMetric]);
  const afterVals = USER_COUNTS.map(u => summaryData.after[u][selectedMetric]);
  const maxVal = Math.max(...beforeVals, ...afterVals, 1) * 1.24;

  const w = 860, h = 290;
  const padL = 68, padR = 24, padT = 30, padB = 46;
  const plotW = w - padL - padR;
  const plotH = h - padT - padB;

  let svg = `<svg viewBox="0 0 ${w} ${h}" width="100%" style="max-width:${w}px;display:block;margin:0 auto" font-family="Segoe UI, Arial, sans-serif">`;

  for (let s = 0; s <= 4; s++) {
    const frac = s / 4;
    const val = maxVal * frac;
    const y = padT + plotH - frac * plotH;
    const lbl = maxVal >= 10 ? Math.round(val).toLocaleString() : val.toFixed(1);
    svg += `<line x1="${padL}" y1="${y}" x2="${padL + plotW}" y2="${y}" stroke="#f1f5f9" stroke-width="1"/>`;
    svg += `<text x="${padL - 10}" y="${y + 4}" text-anchor="end" font-size="11.5" fill="#64748b">${lbl}</text>`;
  }

  svg += `<line x1="${padL}" y1="${padT + plotH}" x2="${padL + plotW}" y2="${padT + plotH}" stroke="#94a3b8" stroke-width="1.5"/>`;

  const groupW = plotW / USER_COUNTS.length;
  const barW = Math.min(72, groupW * 0.28);
  const gap = 14;

  USER_COUNTS.forEach((u, i) => {
    const cx = padL + i * groupW + groupW / 2;
    const bv = beforeVals[i];
    const av = afterVals[i];
    const bh = Math.max((bv / maxVal) * plotH, 3);
    const ah = Math.max((av / maxVal) * plotH, 3);
    const bx = cx - barW - gap / 2;
    const ax = cx + gap / 2;
    const by = padT + plotH - bh;
    const ay = padT + plotH - ah;

    svg += `<rect x="${bx}" y="${by}" width="${barW}" height="${bh}" rx="6" fill="#ef4444"/>`;
    svg += `<rect x="${ax}" y="${ay}" width="${barW}" height="${ah}" rx="6" fill="#10b981"/>`;

    const bLbl = bv >= 100 ? Math.round(bv).toLocaleString() : bv.toFixed(1);
    const aLbl = av >= 100 ? Math.round(av).toLocaleString() : av.toFixed(1);
    svg += `<text x="${bx + barW / 2}" y="${by - 8}" text-anchor="middle" font-size="12" font-weight="700" fill="#b91c1c">${bLbl}</text>`;
    svg += `<text x="${ax + barW / 2}" y="${ay - 8}" text-anchor="middle" font-size="12" font-weight="700" fill="#047857">${aLbl}</text>`;
    svg += `<text x="${cx}" y="${padT + plotH + 24}" text-anchor="middle" font-size="13" font-weight="700" fill="#334155">${u} Users</text>`;
  });

  svg += `</svg>`;
  document.getElementById("interactive-chart").innerHTML = svg;
}

function renderFullTable() {
  const tbody = document.querySelector("#full-table tbody");
  const rows = [];
  USER_COUNTS.forEach(u => {
    const b = summaryData.before[u];
    const a = summaryData.after[u];
    const defs = [
      ["Avg Latency", "avg_ms", "ms"],
      ["p50 (Median)", "p50_ms", "ms"],
      ["p95 Latency", "p95_ms", "ms"],
      ["p99 Latency", "p99_ms", "ms"],
      ["Max Latency", "max_ms", "ms"],
      ["Throughput", "rps", "RPS"]
    ];
    defs.forEach(([label, key, unit]) => {
      const badge = getChangeBadge(key, b[key], a[key]);
      rows.push(`
        <tr>
          <td><strong>${u}</strong></td>
          <td>${label}</td>
          <td>${formatNum(b[key], unit)}</td>
          <td>${formatNum(a[key], unit)}</td>
          <td><span class="tag ${badge.good ? "tag-good" : "tag-bad"}">${badge.text}</span></td>
        </tr>`);
    });
    rows.push(`
      <tr>
        <td><strong>${u}</strong></td>
        <td>Error Rate / Requests</td>
        <td>${b.error_pct.toFixed(2)}% (${b.samples.toLocaleString()})</td>
        <td>${a.error_pct.toFixed(2)}% (${a.samples.toLocaleString()})</td>
        <td><span class="tag tag-good">${b.errors} &rarr; ${a.errors} errors</span></td>
      </tr>`);
  });
  tbody.innerHTML = rows.join("");
}

function setupSimulator() {
  const grid = document.getElementById("sim-grid");
  const status = document.getElementById("sim-status");
  const tiles = [];
  for (let i = 0; i < 100; i++) {
    const div = document.createElement("div");
    div.className = "sim-tile";
    grid.appendChild(div);
    tiles.push(div);
  }

  function resetTiles() {
    if (simTimer) {
      clearInterval(simTimer);
      simTimer = null;
    }
    tiles.forEach(t => { t.className = "sim-tile"; });
  }

  document.getElementById("sim-before-btn").addEventListener("click", () => {
    resetTiles();
    let idx = 0;
    const matchIndex = 74;
    status.innerHTML = `Scanning all <strong>10,000 rows</strong> sequentially (<code>type = ALL</code>, plus <code>Using filesort</code>)...`;
    simTimer = setInterval(() => {
      for (let k = 0; k < 4 && idx < 100; k++, idx++) {
        tiles[idx].classList.add(idx === matchIndex ? "matched" : "scanned");
      }
      if (idx >= 100) {
        clearInterval(simTimer);
        simTimer = null;
        status.innerHTML = `<strong class="text-red">Done!</strong> Examined <strong>10,000 rows</strong> (100/100 blocks) and sorted results. Real MySQL <code>EXPLAIN ANALYZE</code> time: <strong>28.0 ms</strong>.`;
      }
    }, 35);
  });

  document.getElementById("sim-after-btn").addEventListener("click", () => {
    resetTiles();
    tiles.forEach((t, i) => t.classList.add(i === 74 ? "matched" : "skipped"));
    status.innerHTML = `<strong class="text-green">Instant Jump!</strong> Using <code>idx_orders_email_status_created</code> (<code>type = ref</code>), MySQL jumped straight to the <strong>4 matching rows</strong> with zero filesort. Real MySQL <code>EXPLAIN ANALYZE</code> time: <strong>0.0493 ms</strong> (~568&times; faster)!`;
  });

  document.getElementById("sim-reset-btn").addEventListener("click", () => {
    resetTiles();
    status.innerHTML = `Click either button above to compare scanning all <strong>10,000 rows</strong> vs. jumping directly to <strong>4 matching rows</strong>.`;
  });
}

async function init() {
  setupSimulator();

  const res = await fetch("./data/summary.json");
  summaryData = await res.json();

  renderKPIs();
  renderChart();
  renderFullTable();

  document.querySelectorAll(".tab-btn").forEach(btn => {
    btn.addEventListener("click", () => {
      document.querySelectorAll(".tab-btn").forEach(b => {
        b.classList.remove("active");
        b.setAttribute("aria-selected", "false");
      });
      btn.classList.add("active");
      btn.setAttribute("aria-selected", "true");
      selectedUsers = btn.dataset.users;
      renderKPIs();
    });
  });

  document.querySelectorAll(".metric-btn").forEach(btn => {
    btn.addEventListener("click", () => {
      document.querySelectorAll(".metric-btn").forEach(b => b.classList.remove("active"));
      btn.classList.add("active");
      selectedMetric = btn.dataset.metric;
      renderChart();
    });
  });

  const [beforeTxt, afterTxt] = await Promise.all([
    fetch("./data/explain_before.txt").then(r => r.text()),
    fetch("./data/explain_after.txt").then(r => r.text())
  ]);
  document.getElementById("raw-explain-before").textContent = beforeTxt;
  document.getElementById("raw-explain-after").textContent = afterTxt;
}

init().catch(err => {
  document.getElementById("kpi-grid").innerHTML = `<div class="callout callout-warn">Could not load benchmark data: ${err.message}</div>`;
});
