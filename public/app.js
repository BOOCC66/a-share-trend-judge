const form = document.querySelector("#analyzeForm");
const fields = {
  symbol: document.querySelector("#symbol"),
  demo: document.querySelector("#demo")
};
const decisionLabel = document.querySelector("#decisionLabel");
const scoreGauge = document.querySelector("#scoreGauge");
const scoreValue = document.querySelector("#scoreValue");
const warningList = document.querySelector("#warningList");
const ruleGrid = document.querySelector("#ruleGrid");
const metricGrid = document.querySelector("#metricGrid");
const canvas = document.querySelector("#trendChart");
const recommendationGrid = document.querySelector("#recommendationGrid");
const refreshRecommendations = document.querySelector("#refreshRecommendations");

const decisionText = {
  positive: ["趋势确认", "中期趋势和主升条件较完整，可作为重点观察对象。"],
  watch: ["偏强观察", "趋势条件有基础，等待量能或资金继续确认。"],
  danger: ["谨慎回避", "追高、假突破或止盈信号较多。"],
  neutral: ["中性", "多空证据不够集中，先观察指数、ETF资金和量价配合。"]
};

const ruleText = {
  midTrend: {
    title: "找中期趋势股",
    goal: "指数站上60日线 + 行业ETF 20日净流入 + 个股60日线向上"
  },
  mainWave: {
    title: "找主升浪",
    goal: "行业ETF成交额放大 + 个股平台突破 + OBV创新高 + MACD零轴上方"
  },
  avoidChase: {
    title: "防止追高",
    goal: "ETF偏离过高 + RSI极端 + 放量后不能继续上涨"
  },
  falseBreak: {
    title: "防止假突破",
    goal: "ADX<20 + 量能不足 + 指数弱势"
  },
  takeProfit: {
    title: "趋势止盈",
    goal: "跌破20日线且ETF资金转弱；或跌破60日线"
  }
};

const checkText = new Map([
  ["Index above MA60", "指数站上60日线"],
  ["ETF 20-day flow positive", "ETF近20日资金为正"],
  ["Stock MA60 rising", "个股60日线向上"],
  ["Stock above MA60", "个股站上60日线"],
  ["ETF amount expansion", "ETF成交额放大"],
  ["Stock platform breakout", "个股平台突破"],
  ["OBV 60-day new high", "OBV创60日新高"],
  ["MACD above zero", "MACD零轴上方"],
  ["ETF short-term extension", "ETF短线偏离过高"],
  ["RSI extreme zone", "RSI进入极端区"],
  ["Burst amount without follow-through", "放量后不能继续上涨"],
  ["ADX below 20", "ADX低于20"],
  ["Weak amount", "量能不足"],
  ["Weak index", "指数弱势"],
  ["Below MA20 and ETF flow weak", "跌破20日线且ETF资金转弱"],
  ["Below MA60", "跌破60日线"]
]);

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  await loadAnalysis();
});

refreshRecommendations.addEventListener("click", async () => {
  await loadRecommendations();
});

window.addEventListener("resize", () => {
  if (window.currentAnalysis) {
    drawChart(window.currentAnalysis.series);
  }
});

loadAnalysis();
loadRecommendations();

async function loadAnalysis() {
  document.body.classList.add("loading");
  const params = new URLSearchParams({
    symbol: fields.symbol.value.trim()
  });

  if (fields.demo.checked) {
    params.set("demo", "1");
  }

  try {
    const response = await fetch(`/api/analyze?${params}`);
    const data = await response.json();
    if (!response.ok || !data.ok) {
      throw new Error(data.error || "分析失败");
    }
    window.currentAnalysis = data;
    render(data);
  } catch (error) {
    decisionLabel.textContent = "数据请求失败";
    warningList.hidden = false;
    warningList.textContent = error.message;
  } finally {
    document.body.classList.remove("loading");
  }
}

async function loadRecommendations() {
  recommendationGrid.innerHTML = `<article class="recommendation-card"><strong>加载中</strong><span>正在按趋势规则扫描候选股...</span></article>`;
  refreshRecommendations.disabled = true;
  const params = new URLSearchParams({ limit: "5", scan: "8" });
  if (fields.demo.checked) {
    params.set("demo", "1");
  }

  try {
    const response = await fetch(`/api/recommendations?${params}`);
    const data = await response.json();
    if (!response.ok || !data.ok) {
      throw new Error(data.error || "推荐列表加载失败");
    }
    renderRecommendations(data.items || []);
  } catch (error) {
    recommendationGrid.innerHTML = `<article class="recommendation-card"><strong>加载失败</strong><span>${escapeHtml(error.message)}</span></article>`;
  } finally {
    refreshRecommendations.disabled = false;
  }
}

function render(data) {
  const localDecision = decisionText[data.decision.tone] || [data.decision.label, data.decision.text];
  decisionLabel.textContent = `${localDecision[0]}：${localDecision[1]}`;
  scoreValue.textContent = data.score;
  scoreGauge.className = `score-gauge ${data.decision.tone}`;
  renderSelection(data.autoSelection || data.selection, data.inputs);
  renderWarnings(data.warnings);
  renderQuotes(data.quotes);
  renderRules(data.rules);
  renderMetrics(data.indicators);
  drawChart(data.series);
}

function renderSelection(selection, inputs) {
  const etf = selection?.etf || {
    code: window.currentAnalysis?.autoEtfCode,
    name: window.currentAnalysis?.autoEtfName,
    confidence: window.currentAnalysis?.autoEtfConfidence,
    matchedKeyword: window.currentAnalysis?.autoEtfMatchedKeyword,
    verified: window.currentAnalysis?.autoEtfVerified,
    holdingRank: window.currentAnalysis?.autoEtfHoldingRank,
    holdingWeight: window.currentAnalysis?.autoEtfHoldingWeight,
    reportDate: window.currentAnalysis?.autoEtfReportDate,
    overridden: window.currentAnalysis?.autoEtfOverridden
  };
  const index = selection?.index || {
    code: window.currentAnalysis?.autoIndexCode,
    name: window.currentAnalysis?.autoIndexName,
    reason: window.currentAnalysis?.autoIndexReason,
    overridden: window.currentAnalysis?.autoIndexOverridden
  };
  setText("#autoEtf", `${inputs?.etf || "--"} ${etf?.name || ""}`.trim());
  setText("#autoEtfReason", etf?.overridden ? "手动覆盖" : confidenceText(etf));
  setText("#autoIndex", `${inputs?.index || "--"} ${index?.name || ""}`.trim());
  setText("#autoIndexReason", index?.overridden ? "手动覆盖" : indexReason(index?.reason));
}

function renderWarnings(warnings) {
  warningList.hidden = !warnings?.length;
  warningList.textContent = warnings?.join("；") || "";
}

function renderQuotes(quotes) {
  setText("#stockPrice", formatPrice(quotes.stock?.price));
  setText("#stockName", `${quotes.stock?.name || "--"} ${formatPct(quotes.stock?.pctChange)}`);
  setText("#etfPrice", formatPrice(quotes.etf?.price));
  setText("#etfName", `${quotes.etf?.name || "--"} ${formatPct(quotes.etf?.pctChange)}`);
  setText("#indexPrice", formatPrice(quotes.index?.price));
  setText("#indexName", `${quotes.index?.name || "--"} ${formatPct(quotes.index?.pctChange)}`);
}

function renderRules(rules) {
  ruleGrid.innerHTML = rules.map((rule) => {
    const text = ruleText[rule.id] || rule;
    return `
      <article class="rule-card">
        <h3>${escapeHtml(text.title)}</h3>
        <span class="status ${rule.risk && rule.hits ? "risk" : ""}">${escapeHtml(statusText(rule))} · ${rule.hits}/${rule.total}</span>
        <p>${escapeHtml(text.goal)}</p>
        <ul>
          ${rule.checks.map((item) => `
            <li><span class="dot ${item.pass ? "pass" : ""}"></span><span>${escapeHtml(checkText.get(item.label) || item.label)}</span></li>
          `).join("")}
        </ul>
      </article>
    `;
  }).join("");
}

function renderMetrics(indicators) {
  const metrics = [
    ["日期", indicators.latestDate],
    ["指数 / 60日线", `${formatNumber(indicators.indexClose)} / ${formatNumber(indicators.indexMa60)}`],
    ["个股 / 20日线", `${formatNumber(indicators.stockClose)} / ${formatNumber(indicators.stockMa20)}`],
    ["个股 / 60日线", `${formatNumber(indicators.stockClose)} / ${formatNumber(indicators.stockMa60)}`],
    ["ETF成交额倍率", `${formatNumber(indicators.etfAmountRatio)}x`],
    ["ETF 20日资金", formatMoney(indicators.etfFlowNet20)],
    ["ETF资金正流天数", `${indicators.etfFlowPositiveDays20 || 0}/20`],
    ["资金来源", indicators.etfFlowSource],
    ["平台压力位", formatNumber(indicators.platformHigh)],
    ["RSI 14", formatNumber(indicators.rsi14)],
    ["ADX 14", formatNumber(indicators.adx14)],
    ["MACD柱", formatNumber(indicators.macdHistogram)]
  ];

  metricGrid.innerHTML = metrics.map(([label, value]) => `
    <article class="metric">
      <span>${escapeHtml(label)}</span>
      <strong>${escapeHtml(String(value ?? "--"))}</strong>
    </article>
  `).join("");
}

function renderRecommendations(items) {
  if (!items.length) {
    recommendationGrid.innerHTML = `<article class="recommendation-card"><strong>暂无推荐</strong><span>候选股没有形成足够清晰的趋势信号。</span></article>`;
    return;
  }

  recommendationGrid.innerHTML = items.map((item, index) => `
    <article class="recommendation-card">
      <div class="recommendation-rank">${index + 1}</div>
      <div class="recommendation-main">
        <strong>${escapeHtml(item.symbol)} ${escapeHtml(item.name || "")}</strong>
        <span>${escapeHtml(decisionText[item.decision?.tone]?.[0] || item.decision?.label || "观察")} · 综合分 ${formatNumber(item.score)}</span>
      </div>
      <div class="recommendation-meta">
        <span>ETF：${escapeHtml(item.etf || "--")} ${escapeHtml(item.etfName || "")}</span>
        <span>${item.etfVerified ? `真实持仓 · 第${item.etfHoldingRank || "--"}大 · ${formatNumber(item.etfHoldingWeight)}%` : "ETF未验证"}</span>
      </div>
      <div class="recommendation-tags">
        ${item.stockMa60Rising ? "<span>60日线上行</span>" : ""}
        ${item.stockAboveMa60 ? "<span>站上60日线</span>" : ""}
        ${item.etfFlowStrong ? "<span>ETF资金强</span>" : ""}
        ${item.riskHits ? `<span class="risk-tag">风险${item.riskHits}</span>` : "<span>风险低</span>"}
      </div>
    </article>
  `).join("");
}

function drawChart(series) {
  const ctx = canvas.getContext("2d");
  const rect = canvas.getBoundingClientRect();
  const scale = window.devicePixelRatio || 1;
  canvas.width = Math.floor(rect.width * scale);
  canvas.height = Math.floor(rect.height * scale);
  ctx.scale(scale, scale);

  const width = rect.width;
  const height = rect.height;
  ctx.clearRect(0, 0, width, height);
  ctx.fillStyle = "#ffffff";
  ctx.fillRect(0, 0, width, height);

  drawGrid(ctx, width, height);
  drawLine(ctx, normalize(series.stock), width, height, "#0e7c66", 2.6);
  drawLine(ctx, normalize(series.etf), width, height, "#a56200", 2);
  drawLine(ctx, normalize(series.index), width, height, "#2563a9", 2);
  drawLegend(ctx);
}

function normalize(rows) {
  const base = rows[0]?.close || 1;
  return rows.map((row) => ({
    date: row.date,
    value: (row.close / base - 1) * 100
  }));
}

function drawGrid(ctx, width, height) {
  ctx.strokeStyle = "#e5ebf2";
  ctx.lineWidth = 1;
  for (let i = 1; i < 5; i += 1) {
    const y = height * i / 5;
    ctx.beginPath();
    ctx.moveTo(0, y);
    ctx.lineTo(width, y);
    ctx.stroke();
  }
}

function drawLine(ctx, points, width, height, color, lineWidth) {
  const values = points.map((point) => point.value);
  const all = [
    ...normalize(window.currentAnalysis.series.stock).map((point) => point.value),
    ...normalize(window.currentAnalysis.series.etf).map((point) => point.value),
    ...normalize(window.currentAnalysis.series.index).map((point) => point.value)
  ];
  const min = Math.min(...all);
  const max = Math.max(...all);
  const pad = Math.max((max - min) * 0.16, 1);

  ctx.strokeStyle = color;
  ctx.lineWidth = lineWidth;
  ctx.beginPath();
  values.forEach((value, index) => {
    const x = points.length === 1 ? 0 : index / (points.length - 1) * width;
    const y = height - ((value - min + pad) / (max - min + pad * 2)) * height;
    if (index === 0) {
      ctx.moveTo(x, y);
    } else {
      ctx.lineTo(x, y);
    }
  });
  ctx.stroke();
}

function drawLegend(ctx) {
  const items = [
    ["个股", "#0e7c66"],
    ["ETF", "#a56200"],
    ["指数", "#2563a9"]
  ];
  ctx.font = "13px Microsoft YaHei, Arial";
  items.forEach(([label, color], index) => {
    const x = 18 + index * 72;
    ctx.fillStyle = color;
    ctx.fillRect(x, 16, 18, 4);
    ctx.fillStyle = "#425063";
    ctx.fillText(label, x + 24, 21);
  });
}

function statusText(rule) {
  if (rule.risk) {
    if (rule.status === "High risk") return "高风险";
    if (rule.status === "Risk on") return "有风险";
    return "未触发";
  }
  if (rule.status === "Strong match") return "强匹配";
  if (rule.status === "Partial match") return "部分匹配";
  return "不足";
}

function confidenceText(etf) {
  if (etf?.verified) {
    const weight = Number.isFinite(Number(etf.holdingWeight)) ? `，占净值${Number(etf.holdingWeight).toFixed(2)}%` : "";
    const rank = etf.holdingRank ? `第${etf.holdingRank}大持仓` : "真实持仓";
    const date = etf.reportDate ? `，${etf.reportDate}` : "";
    return `已验证：${rank}${weight}${date}`;
  }
  if (etf?.confidence === "fallback-unverified") return "未查到真实持仓，使用宽基兜底";
  if (etf?.confidence === "unverified") return "持仓接口不可用，暂用候选";
  if (etf?.matchedKeyword) return `匹配关键词：${etf.matchedKeyword}`;
  return "自动匹配";
}

function indexReason(reason) {
  const map = {
    "STAR Market stock": "科创板",
    "ChiNext stock": "创业板",
    "Shenzhen stock": "深市",
    "Beijing Stock Exchange stock": "北交所",
    "Shanghai stock": "沪市"
  };
  return map[reason] || "自动匹配";
}

function setText(selector, value) {
  document.querySelector(selector).textContent = value;
}

function formatPrice(value) {
  return Number.isFinite(value) ? value.toFixed(value > 100 ? 2 : 3) : "--";
}

function formatNumber(value) {
  return Number.isFinite(Number(value)) ? Number(value).toLocaleString("zh-CN", { maximumFractionDigits: 2 }) : "--";
}

function formatPct(value) {
  if (!Number.isFinite(Number(value))) {
    return "--";
  }
  const number = Number(value);
  return `${number >= 0 ? "+" : ""}${number.toFixed(2)}%`;
}

function formatMoney(value) {
  const number = Number(value);
  if (!Number.isFinite(number)) {
    return "--";
  }
  if (Math.abs(number) >= 100000000) {
    return `${(number / 100000000).toFixed(2)}亿`;
  }
  if (Math.abs(number) >= 10000) {
    return `${(number / 10000).toFixed(2)}万`;
  }
  return number.toFixed(0);
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (char) => ({
    "&": "&amp;",
    "<": "&lt;",
    ">": "&gt;",
    "\"": "&quot;",
    "'": "&#039;"
  }[char]));
}
