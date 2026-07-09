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

const ETF_CATALOG = [
  ["512690", "酒ETF", ["白酒", "酒", "茅台", "五粮液", "食品", "饮料", "消费"]],
  ["512800", "银行ETF", ["银行"]],
  ["512880", "证券ETF", ["证券", "券商"]],
  ["512070", "保险ETF", ["保险"]],
  ["512170", "医疗ETF", ["医疗", "医药", "药", "生物"]],
  ["512480", "半导体ETF", ["半导体", "芯片", "集成电路"]],
  ["515030", "新能源车ETF", ["新能源", "汽车", "电池", "锂电"]],
  ["515790", "光伏ETF", ["光伏", "太阳能"]],
  ["512660", "军工ETF", ["军工", "国防", "航空", "航天"]],
  ["512720", "计算机ETF", ["计算机", "软件", "人工智能", "信创"]],
  ["515880", "通信ETF", ["通信", "5G"]],
  ["515260", "电子ETF", ["电子"]],
  ["510300", "沪深300ETF", []],
  ["510500", "中证500ETF", []],
  ["510050", "上证50ETF", []],
  ["159915", "创业板ETF", []],
  ["588000", "科创50ETF", []],
  ["159949", "创业板50ETF", []]
].map(([code, name, keywords]) => ({ code, name, keywords }));

const SYMBOL_ETF = {
  "600519": "512690",
  "000858": "512690",
  "000568": "512690",
  "600036": "512800",
  "601398": "512800",
  "601318": "512070",
  "600030": "512880",
  "000776": "512880",
  "300750": "515030",
  "002594": "515030",
  "601012": "515790",
  "300274": "515790",
  "688981": "512480"
};

const RECOMMEND_UNIVERSE = ["600519", "000858", "300750", "002594", "601318", "600036", "600030", "688981"];

const decisionText = {
  positive: ["趋势确认", "中期趋势和主升条件较完整，可作为重点观察对象。"],
  watch: ["偏强观察", "趋势条件有基础，等待量能或资金继续确认。"],
  danger: ["谨慎回避", "追高、假突破或止盈信号较多。"],
  neutral: ["中性", "多空证据不够集中，先观察指数、ETF资金和量价配合。"]
};

const ruleText = {
  midTrend: ["找中期趋势股", "指数站上60日线 + 行业ETF 20日净流入 + 个股60日线向上"],
  mainWave: ["找主升浪", "行业ETF成交额放大 + 个股平台突破 + OBV创新高 + MACD零轴上方"],
  avoidChase: ["防止追高", "ETF偏离过高 + RSI极端 + 放量后不能继续上涨"],
  falseBreak: ["防止假突破", "ADX<20 + 量能不足 + 指数弱势"],
  takeProfit: ["趋势止盈", "跌破20日线且ETF资金转弱；或跌破60日线"]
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

form.addEventListener("submit", (event) => {
  event.preventDefault();
  loadAnalysis();
});

refreshRecommendations.addEventListener("click", () => loadRecommendations());
window.addEventListener("resize", () => window.currentAnalysis && drawChart(window.currentAnalysis.series));

loadAnalysis();
loadRecommendations();

async function loadAnalysis() {
  document.body.classList.add("loading");
  try {
    const data = await analyze(fields.symbol.value.trim(), fields.demo.checked);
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
  recommendationGrid.innerHTML = `<article class="recommendation-card"><strong>加载中</strong><span>正在扫描候选股...</span></article>`;
  refreshRecommendations.disabled = true;
  try {
    const items = [];
    for (const symbol of RECOMMEND_UNIVERSE.slice(0, 5)) {
      try {
        const item = await analyze(symbol, fields.demo.checked);
        const riskHits = item.rules.filter((rule) => rule.risk && rule.hits > 0).length;
        items.push({
          symbol: item.inputs.symbol,
          name: item.quotes.stock.name,
          price: item.quotes.stock.price,
          pctChange: item.quotes.stock.pctChange,
          etf: item.inputs.etf,
          etfName: item.autoEtfName,
          etfVerified: item.autoEtfVerified,
          etfHoldingRank: item.autoEtfHoldingRank,
          etfHoldingWeight: item.autoEtfHoldingWeight,
          score: item.score,
          decision: item.decision,
          riskHits,
          stockMa60Rising: item.indicators.stockMa60Rising,
          stockAboveMa60: item.indicators.stockAboveMa60,
          etfFlowStrong: item.indicators.etfFlowStrong
        });
      } catch {
        // Ignore a failed candidate so the list can still render.
      }
    }
    items.sort((a, b) => b.score - a.score || a.riskHits - b.riskHits || Number(b.etfVerified) - Number(a.etfVerified));
    renderRecommendations(items.slice(0, 5));
  } catch (error) {
    recommendationGrid.innerHTML = `<article class="recommendation-card"><strong>加载失败</strong><span>${escapeHtml(error.message)}</span></article>`;
  } finally {
    refreshRecommendations.disabled = false;
  }
}

async function analyze(rawSymbol, useDemo = false) {
  const symbol = normalizeCode(rawSymbol || "600519");
  const autoIndex = getAutoIndex(symbol);

  if (useDemo) {
    return buildAnalysis(symbol, "512690", autoIndex, makeDemoQuote(symbol), makeDemoQuote("512690"), makeDemoQuote(autoIndex.code), demoSeries(145, 0.68, 1.03, 98000000), demoSeries(1.28, 0.012, 1.01, 640000000), demoSeries(3180, 7.5, 1.006, 410000000000), demoFlow(), {
      code: "512690",
      name: "酒ETF",
      verified: true,
      holdingRank: 1,
      holdingWeight: 17.26,
      reportDate: "2026-03-31",
      confidence: "demo"
    }, "demo", ["当前使用演示数据。"]);
  }

  const stockQuote = await fetchQuote(symbol, "stock");
  const autoEtf = await resolveVerifiedEtf(symbol, stockQuote);
  const etf = autoEtf.code;
  const [stockRows, etfRows, indexRows, etfQuote, indexQuote] = await Promise.all([
    fetchKlines(symbol, "stock"),
    fetchKlines(etf, "etf"),
    fetchKlines(autoIndex.code, "index"),
    fetchQuote(etf, "etf"),
    fetchQuote(autoIndex.code, "index")
  ]);
  let flow;
  let warnings = [];
  try {
    flow = await fetchFundFlow(etf);
  } catch {
    flow = inferFlow(etfRows);
    warnings.push("ETF资金流接口不可用，已用量价推算资金强弱。");
  }

  return buildAnalysis(symbol, etf, autoIndex, stockQuote, etfQuote, indexQuote, stockRows, etfRows, indexRows, flow, autoEtf, "eastmoney-public", warnings);
}

function buildAnalysis(symbol, etf, autoIndex, stockQuote, etfQuote, indexQuote, stockRows, etfRows, indexRows, flow, autoEtf, provider, warnings) {
  const indicators = buildIndicators(stockRows, etfRows, indexRows, flow);
  const rules = evaluateRules(indicators);
  const score = Math.round(rules.reduce((sum, rule) => sum + rule.score, 0));
  return {
    ok: true,
    provider,
    requestedAt: new Date().toISOString(),
    inputs: { symbol, etf, index: autoIndex.code },
    autoEtfCode: etf,
    autoEtfName: autoEtf.name,
    autoEtfConfidence: autoEtf.confidence,
    autoEtfVerified: Boolean(autoEtf.verified),
    autoEtfHoldingRank: autoEtf.holdingRank,
    autoEtfHoldingWeight: autoEtf.holdingWeight,
    autoEtfReportDate: autoEtf.reportDate,
    autoIndexCode: autoIndex.code,
    autoIndexName: autoIndex.name,
    autoIndexReason: autoIndex.reason,
    quotes: { stock: stockQuote, etf: etfQuote, index: indexQuote },
    indicators,
    rules,
    score,
    decision: makeDecision(score, rules),
    series: { stock: stockRows.slice(-80), etf: etfRows.slice(-80), index: indexRows.slice(-80) },
    warnings
  };
}

function render(data) {
  const localDecision = decisionText[data.decision.tone] || [data.decision.label, data.decision.text];
  decisionLabel.textContent = `${localDecision[0]}：${localDecision[1]}`;
  scoreValue.textContent = data.score;
  scoreGauge.className = `score-gauge ${data.decision.tone}`;
  renderSelection(data);
  renderWarnings(data.warnings);
  renderQuotes(data.quotes);
  renderRules(data.rules);
  renderMetrics(data.indicators);
  drawChart(data.series);
}

function renderSelection(data) {
  setText("#autoEtf", `${data.inputs.etf || "--"} ${data.autoEtfName || ""}`.trim());
  setText("#autoEtfReason", confidenceText(data));
  setText("#autoIndex", `${data.inputs.index || "--"} ${data.autoIndexName || ""}`.trim());
  setText("#autoIndexReason", indexReason(data.autoIndexReason));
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
    const [title, goal] = ruleText[rule.id] || [rule.title, rule.goal];
    return `<article class="rule-card"><h3>${escapeHtml(title)}</h3><span class="status ${rule.risk && rule.hits ? "risk" : ""}">${escapeHtml(statusText(rule))} · ${rule.hits}/${rule.total}</span><p>${escapeHtml(goal)}</p><ul>${rule.checks.map((item) => `<li><span class="dot ${item.pass ? "pass" : ""}"></span><span>${escapeHtml(checkText.get(item.label) || item.label)}</span></li>`).join("")}</ul></article>`;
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
  metricGrid.innerHTML = metrics.map(([label, value]) => `<article class="metric"><span>${escapeHtml(label)}</span><strong>${escapeHtml(String(value ?? "--"))}</strong></article>`).join("");
}

function renderRecommendations(items) {
  if (!items.length) {
    recommendationGrid.innerHTML = `<article class="recommendation-card"><strong>暂无推荐</strong><span>候选股没有形成足够清晰的趋势信号。</span></article>`;
    return;
  }
  recommendationGrid.innerHTML = items.map((item, index) => `<article class="recommendation-card"><div class="recommendation-rank">${index + 1}</div><div class="recommendation-main"><strong>${escapeHtml(item.symbol)} ${escapeHtml(item.name || "")}</strong><span>${escapeHtml(decisionText[item.decision?.tone]?.[0] || item.decision?.label || "观察")} · 综合分 ${formatNumber(item.score)}</span></div><div class="recommendation-meta"><span>ETF：${escapeHtml(item.etf || "--")} ${escapeHtml(item.etfName || "")}</span><span>${item.etfVerified ? `真实持仓 · 第${item.etfHoldingRank || "--"}大 · ${formatNumber(item.etfHoldingWeight)}%` : "ETF未验证"}</span></div><div class="recommendation-tags">${item.stockMa60Rising ? "<span>60日线上行</span>" : ""}${item.stockAboveMa60 ? "<span>站上60日线</span>" : ""}${item.etfFlowStrong ? "<span>ETF资金强</span>" : ""}${item.riskHits ? `<span class="risk-tag">风险${item.riskHits}</span>` : "<span>风险低</span>"}</div></article>`).join("");
}

function fetchQuote(code, type) {
  const fields = "f43,f57,f58,f169,f170,f46,f44,f45,f47,f48,f60,f152,f167,f168,f127,f128,f129";
  return jsonp(`https://push2.eastmoney.com/api/qt/stock/get?secid=${toSecid(code, type)}&fields=${encodeURIComponent(fields)}`).then((json) => {
    const d = json.data || {};
    return {
      code: d.f57 || code,
      name: d.f58 || code,
      price: scaled(d.f43, d.f152),
      change: scaled(d.f169, d.f152),
      pctChange: scaled(d.f170, d.f152),
      open: scaled(d.f46, d.f152),
      high: scaled(d.f44, d.f152),
      low: scaled(d.f45, d.f152),
      prevClose: scaled(d.f60, d.f152),
      volume: Number(d.f47),
      amount: Number(d.f48),
      industry: d.f127 || "",
      area: d.f128 || "",
      theme: d.f129 || "",
      volumeRatio: scaled(d.f167, d.f152),
      turnover: scaled(d.f168, d.f152)
    };
  });
}

function fetchKlines(code, type) {
  const fields1 = "f1,f2,f3,f4,f5,f6,f7,f8";
  const fields2 = "f51,f52,f53,f54,f55,f56,f57,f58,f59,f60,f61";
  return jsonp(`https://push2his.eastmoney.com/api/qt/stock/kline/get?secid=${toSecid(code, type)}&klt=101&fqt=1&lmt=180&end=20500101&iscca=1&fields1=${encodeURIComponent(fields1)}&fields2=${encodeURIComponent(fields2)}`).then((json) => {
    const rows = json.data?.klines || [];
    if (rows.length < 65) throw new Error(`日线数据不足：${code}`);
    return rows.map((line) => {
      const [date, open, close, high, low, volume, amount, amplitude, pctChange, change, turnover] = String(line).split(",");
      return { date, open: +open, close: +close, high: +high, low: +low, volume: +volume, amount: +amount, amplitude: +amplitude, pctChange: +pctChange, change: +change, turnover: +turnover };
    });
  });
}

function fetchFundFlow(etf) {
  const fields1 = "f1,f2,f3,f7";
  const fields2 = "f51,f52,f53,f54,f55,f56,f57,f58,f59,f60,f61,f62,f63";
  return jsonp(`https://push2his.eastmoney.com/api/qt/stock/fflow/daykline/get?lmt=100&klt=101&secid=${toSecid(etf, "etf")}&fields1=${encodeURIComponent(fields1)}&fields2=${encodeURIComponent(fields2)}`).then((json) => {
    const rows = (json.data?.klines || []).map((line) => {
      const f = String(line).split(",");
      return { date: f[0], mainNet: +f[1] };
    });
    if (rows.length < 20) throw new Error("资金流数据不足");
    const latest20 = rows.slice(-20);
    return { source: "eastmoney-fund-flow", latest: rows.at(-1), net20: sum(latest20.map((r) => r.mainNet)), positiveDays20: latest20.filter((r) => r.mainNet > 0).length };
  });
}

async function resolveVerifiedEtf(symbol, quote) {
  const candidates = candidateEtfs(symbol, quote);
  const matches = [];
  for (const candidate of candidates) {
    try {
      const holding = await fetchHolding(candidate, symbol);
      if (holding) matches.push(holding);
    } catch {
      // keep trying other ETFs
    }
    if (matches.length >= 5) break;
  }
  if (matches.length) {
    matches.sort((a, b) => (b.holdingWeight || 0) - (a.holdingWeight || 0) || (a.holdingRank || 999) - (b.holdingRank || 999));
    return matches[0];
  }
  const fallback = etfByCode(SYMBOL_ETF[symbol] || "510300");
  return { ...fallback, verified: false, confidence: "fallback-unverified", reason: "未查到真实持仓，使用候选ETF" };
}

function candidateEtfs(symbol, quote) {
  const seen = new Set();
  const out = [];
  const add = (candidate) => {
    if (candidate && !seen.has(candidate.code)) {
      seen.add(candidate.code);
      out.push(candidate);
    }
  };
  add(etfByCode(SYMBOL_ETF[symbol]));
  const text = `${symbol} ${quote?.name || ""} ${quote?.industry || ""} ${quote?.theme || ""}`;
  ETF_CATALOG.forEach((candidate) => {
    if (candidate.keywords.some((keyword) => keyword && text.includes(keyword))) add(candidate);
  });
  ETF_CATALOG.forEach(add);
  return out;
}

function fetchHolding(candidate, symbol) {
  return loadEastmoneyFundData(`https://fundf10.eastmoney.com/FundArchivesDatas.aspx?type=jjcc&code=${candidate.code}&topline=200&year=&month=`).then((api) => {
    const html = api?.content || "";
    if (!html.includes(symbol)) return null;
    const reportDate = html.match(/<font class='px12'>([^<]+)<\/font>/)?.[1] || "";
    const row = html.match(new RegExp(`<tr>[\\s\\S]*?${symbol}[\\s\\S]*?<\\/tr>`))?.[0] || "";
    const rankMatch = row.match(new RegExp(`<tr><td>(\\d+)<\\/td><td><a[^>]*>${symbol}<\\/a><\\/td><td[^>]*><a[^>]*>([^<]+)<\\/a>`));
    const clean = row.replace(/<[^>]+>/g, "|").replace(/\|+/g, "|");
    const fields = clean.split("|").filter(Boolean);
    const weight = Number((fields.find((field) => /^\d+(\.\d+)?%$/.test(field)) || "").replace("%", ""));
    return { ...candidate, verified: true, confidence: "verified", holdingRank: rankMatch ? Number(rankMatch[1]) : null, holdingStockName: rankMatch?.[2] || "", holdingWeight: Number.isFinite(weight) ? weight : null, reportDate };
  });
}

function buildIndicators(stockRows, etfRows, indexRows, flow) {
  const stock = summarize(stockRows);
  const etf = summarize(etfRows);
  const index = summarize(indexRows);
  const stockRsi = rsi(stockRows.map((r) => r.close));
  const stockMacd = macd(stockRows.map((r) => r.close));
  const stockObv = obv(stockRows);
  const stockAdx = adx(stockRows);
  const today = stockRows.at(-1);
  const yesterday = stockRows.at(-2);
  const platformHigh = Math.max(...stockRows.slice(-21, -1).map((r) => r.high));
  const previousObvHigh = Math.max(...stockObv.slice(-61, -1));
  const etfAmount5 = avg(etfRows.slice(-5).map((r) => r.amount));
  const etfAmount20 = avg(etfRows.slice(-20).map((r) => r.amount));
  const stockAmount5 = avg(stockRows.slice(-5).map((r) => r.amount));
  const stockAmount20 = avg(stockRows.slice(-20).map((r) => r.amount));
  const indexSlope20 = indexRows.at(-1).close - indexRows.at(-20).close;
  const etfFlowStrong = flow.net20 > 0 && flow.positiveDays20 >= 10;
  const etfFlowWeak = flow.net20 < 0 || flow.positiveDays20 <= 8;
  return {
    indexAboveMa60: index.close > index.ma60,
    indexStrong: index.close > index.ma60 && indexSlope20 > 0,
    indexClose: round(index.close),
    indexMa60: round(index.ma60),
    stockClose: round(stock.close),
    stockMa20: round(stock.ma20),
    stockMa60: round(stock.ma60),
    stockMa60Rising: stock.ma60Slope > 0,
    stockAboveMa20: stock.close > stock.ma20,
    stockAboveMa60: stock.close > stock.ma60,
    etfClose: round(etf.close),
    etfMa20: round(etf.ma20),
    etfAmountRatio: round(etfAmount5 / Math.max(etfAmount20, 1), 2),
    etfFlowNet20: round(flow.net20),
    etfFlowPositiveDays20: flow.positiveDays20,
    etfFlowSource: flow.source,
    etfFlowStrong,
    etfFlowWeak,
    platformBreakout: today.close > platformHigh && today.amount > stockAmount20 * 1.15,
    platformHigh: round(platformHigh),
    obvNewHigh: stockObv.at(-1) > previousObvHigh,
    macdAboveZero: stockMacd.macd.at(-1) > 0 && stockMacd.dif.at(-1) > 0,
    macdHistogram: round(stockMacd.macd.at(-1), 3),
    rsi14: round(stockRsi.at(-1), 1),
    adx14: round(stockAdx.at(-1), 1),
    stockAmountRatio: round(stockAmount5 / Math.max(stockAmount20, 1), 2),
    cannotContinueAfterBurst: yesterday.amount > stockAmount20 * 2.2 && today.close <= yesterday.close * 1.01,
    etfPremiumRisk: etf.close > etf.ma20 * 1.12 && etf.pctChange > 5 && today.amount > stockAmount20 * 1.8,
    latestDate: today.date
  };
}

function evaluateRules(i) {
  return [
    rule("midTrend", 24, false, [["Index above MA60", i.indexAboveMa60], ["ETF 20-day flow positive", i.etfFlowStrong], ["Stock MA60 rising", i.stockMa60Rising], ["Stock above MA60", i.stockAboveMa60]]),
    rule("mainWave", 28, false, [["ETF amount expansion", i.etfAmountRatio >= 1.25], ["Stock platform breakout", i.platformBreakout], ["OBV 60-day new high", i.obvNewHigh], ["MACD above zero", i.macdAboveZero]]),
    rule("avoidChase", 18, true, [["ETF short-term extension", i.etfPremiumRisk], ["RSI extreme zone", i.rsi14 >= 78], ["Burst amount without follow-through", i.cannotContinueAfterBurst]]),
    rule("falseBreak", 16, true, [["ADX below 20", i.adx14 < 20], ["Weak amount", i.stockAmountRatio < 0.9], ["Weak index", !i.indexStrong]]),
    rule("takeProfit", 14, true, [["Below MA20 and ETF flow weak", !i.stockAboveMa20 && i.etfFlowWeak], ["Below MA60", !i.stockAboveMa60]])
  ];
}

function rule(id, weight, risk, checks) {
  const hits = checks.filter(([, pass]) => pass).length;
  const raw = hits / checks.length;
  return { id, weight, risk, hits, total: checks.length, score: round((risk ? -weight : weight) * raw, 1), status: risk ? (raw >= 0.67 ? "High risk" : raw > 0 ? "Risk on" : "Not triggered") : (raw >= 0.75 ? "Strong match" : raw >= 0.5 ? "Partial match" : "Weak"), checks: checks.map(([label, pass]) => ({ label, pass })) };
}

function makeDecision(score, rules) {
  const riskHits = rules.filter((rule) => rule.risk && rule.hits > 0).length;
  if (score >= 36 && riskHits === 0) return { label: "Trend confirmed", tone: "positive", text: "" };
  if (score >= 18 && riskHits <= 1) return { label: "Strong watch", tone: "watch", text: "" };
  if (riskHits >= 2 || score < 0) return { label: "Caution", tone: "danger", text: "" };
  return { label: "Neutral", tone: "neutral", text: "" };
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
  ctx.fillStyle = "#fff";
  ctx.fillRect(0, 0, width, height);
  ctx.strokeStyle = "#e5ebf2";
  for (let i = 1; i < 5; i++) {
    const y = height * i / 5;
    ctx.beginPath();
    ctx.moveTo(0, y);
    ctx.lineTo(width, y);
    ctx.stroke();
  }
  const all = [...normalize(series.stock), ...normalize(series.etf), ...normalize(series.index)].map((p) => p.value);
  const min = Math.min(...all);
  const max = Math.max(...all);
  const pad = Math.max((max - min) * 0.16, 1);
  [["个股", series.stock, "#0e7c66", 2.6], ["ETF", series.etf, "#a56200", 2], ["指数", series.index, "#2563a9", 2]].forEach(([label, rows, color, lineWidth], legendIndex) => {
    const points = normalize(rows);
    ctx.strokeStyle = color;
    ctx.lineWidth = lineWidth;
    ctx.beginPath();
    points.forEach((point, index) => {
      const x = index / Math.max(points.length - 1, 1) * width;
      const y = height - ((point.value - min + pad) / (max - min + pad * 2)) * height;
      index ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
    });
    ctx.stroke();
    const x = 18 + legendIndex * 72;
    ctx.fillStyle = color;
    ctx.fillRect(x, 16, 18, 4);
    ctx.fillStyle = "#425063";
    ctx.font = "13px Microsoft YaHei, Arial";
    ctx.fillText(label, x + 24, 21);
  });
}

function jsonp(url) {
  return new Promise((resolve, reject) => {
    const cb = `__em_cb_${Date.now()}_${Math.random().toString(16).slice(2)}`;
    const script = document.createElement("script");
    const sep = url.includes("?") ? "&" : "?";
    const timer = setTimeout(() => cleanup(new Error("东方财富接口超时")), 15000);
    window[cb] = (data) => cleanup(null, data);
    script.onerror = () => cleanup(new Error("东方财富接口加载失败"));
    script.src = `${url}${sep}cb=${cb}`;
    document.head.appendChild(script);
    function cleanup(error, data) {
      clearTimeout(timer);
      script.remove();
      delete window[cb];
      error ? reject(error) : resolve(data);
    }
  });
}

function loadEastmoneyFundData(url) {
  return new Promise((resolve, reject) => {
    const previous = window.apidata;
    delete window.apidata;
    const script = document.createElement("script");
    const timer = setTimeout(() => cleanup(new Error("ETF持仓接口超时")), 15000);
    script.onerror = () => cleanup(new Error("ETF持仓接口加载失败"));
    script.onload = () => cleanup(null, window.apidata);
    script.src = `${url}&v=${Date.now()}`;
    document.head.appendChild(script);
    function cleanup(error, data) {
      clearTimeout(timer);
      script.remove();
      if (previous === undefined) delete window.apidata;
      else window.apidata = previous;
      error ? reject(error) : resolve(data);
    }
  });
}

function summarize(rows) {
  const closes = rows.map((r) => r.close);
  const ma60 = rolling(closes, 60);
  return { close: rows.at(-1).close, ma20: avg(closes.slice(-20)), ma60: ma60.at(-1), ma60Slope: ma60.at(-1) - ma60.at(-6), pctChange: rows.at(-1).pctChange };
}

function rolling(values, period) {
  return values.map((_, index) => index + 1 < period ? NaN : avg(values.slice(index + 1 - period, index + 1)));
}

function rsi(closes, period = 14) {
  const out = Array(closes.length).fill(NaN);
  let gain = 0, loss = 0;
  for (let i = 1; i <= period; i++) {
    const diff = closes[i] - closes[i - 1];
    gain += Math.max(diff, 0);
    loss += Math.max(-diff, 0);
  }
  gain /= period;
  loss /= period;
  out[period] = loss === 0 ? 100 : 100 - 100 / (1 + gain / loss);
  for (let i = period + 1; i < closes.length; i++) {
    const diff = closes[i] - closes[i - 1];
    gain = (gain * (period - 1) + Math.max(diff, 0)) / period;
    loss = (loss * (period - 1) + Math.max(-diff, 0)) / period;
    out[i] = loss === 0 ? 100 : 100 - 100 / (1 + gain / loss);
  }
  return out;
}

function ema(values, period) {
  const alpha = 2 / (period + 1);
  let previous = values[0];
  return values.map((value, index) => previous = index === 0 ? value : value * alpha + previous * (1 - alpha));
}

function macd(closes) {
  const fast = ema(closes, 12);
  const slow = ema(closes, 26);
  const dif = closes.map((_, i) => fast[i] - slow[i]);
  const dea = ema(dif, 9);
  return { dif, dea, macd: dif.map((value, i) => (value - dea[i]) * 2) };
}

function obv(rows) {
  const out = [0];
  for (let i = 1; i < rows.length; i++) out.push(out.at(-1) + Math.sign(rows[i].close - rows[i - 1].close) * rows[i].volume);
  return out;
}

function adx(rows, period = 14) {
  const tr = [0], plusDm = [0], minusDm = [0];
  for (let i = 1; i < rows.length; i++) {
    const c = rows[i], p = rows[i - 1];
    const up = c.high - p.high, down = p.low - c.low;
    tr.push(Math.max(c.high - c.low, Math.abs(c.high - p.close), Math.abs(c.low - p.close)));
    plusDm.push(up > down && up > 0 ? up : 0);
    minusDm.push(down > up && down > 0 ? down : 0);
  }
  const atr = wilder(tr, period), plus = wilder(plusDm, period), minus = wilder(minusDm, period);
  const dx = rows.map((_, i) => {
    if (!atr[i]) return 0;
    const plusDi = 100 * plus[i] / atr[i], minusDi = 100 * minus[i] / atr[i];
    return 100 * Math.abs(plusDi - minusDi) / Math.max(plusDi + minusDi, 0.000001);
  });
  return wilder(dx, period);
}

function wilder(values, period) {
  const out = Array(values.length).fill(NaN);
  let seed = sum(values.slice(1, period + 1));
  out[period] = seed / period;
  for (let i = period + 1; i < values.length; i++) {
    seed = seed - seed / period + values[i];
    out[i] = seed / period;
  }
  return out;
}

function inferFlow(rows) {
  const flowRows = rows.slice(-100).map((row) => ({ date: row.date, mainNet: row.pctChange >= 0 ? row.amount * 0.12 : -row.amount * 0.12 }));
  const latest20 = flowRows.slice(-20);
  return { source: "price-volume-proxy", latest: flowRows.at(-1), net20: sum(latest20.map((r) => r.mainNet)), positiveDays20: latest20.filter((r) => r.mainNet > 0).length };
}

function getAutoIndex(code) {
  if (code.startsWith("688")) return { code: "000688", name: "科创50", reason: "STAR Market stock" };
  if (code.startsWith("300") || code.startsWith("301")) return { code: "399006", name: "创业板指", reason: "ChiNext stock" };
  if (code.startsWith("0") || code.startsWith("2") || code.startsWith("3")) return { code: "399001", name: "深证成指", reason: "Shenzhen stock" };
  if (code.startsWith("8") || code.startsWith("4")) return { code: "899050", name: "北证50", reason: "Beijing Stock Exchange stock" };
  return { code: "000001", name: "上证指数", reason: "Shanghai stock" };
}

function toSecid(code, type) {
  if (type === "index") {
    if (code.startsWith("000") || code.startsWith("688")) return `1.${code}`;
    return `0.${code}`;
  }
  return code.startsWith("6") || code.startsWith("5") || code.startsWith("9") ? `1.${code}` : `0.${code}`;
}

function etfByCode(code) {
  return ETF_CATALOG.find((item) => item.code === code) || { code, name: code, keywords: [] };
}

function normalize(rows) {
  const base = rows[0]?.close || 1;
  return rows.map((row) => ({ date: row.date, value: (row.close / base - 1) * 100 }));
}

function normalizeCode(value) {
  const code = String(value).replace(/[^\d]/g, "");
  if (!/^\d{6}$/.test(code)) throw new Error("请输入6位A股代码");
  return code;
}

function scaled(value, scale) {
  const number = Number(value);
  const divisor = Number(scale) || 100;
  return Number.isFinite(number) ? number / divisor : null;
}

function avg(values) {
  const finite = values.filter(Number.isFinite);
  return finite.length ? sum(finite) / finite.length : NaN;
}

function sum(values) {
  return values.reduce((total, value) => total + (Number.isFinite(value) ? value : 0), 0);
}

function round(value, digits = 2) {
  if (!Number.isFinite(value)) return null;
  const factor = 10 ** digits;
  return Math.round(value * factor) / factor;
}

function statusText(rule) {
  if (rule.risk) return rule.status === "High risk" ? "高风险" : rule.status === "Risk on" ? "有风险" : "未触发";
  return rule.status === "Strong match" ? "强匹配" : rule.status === "Partial match" ? "部分匹配" : "不足";
}

function confidenceText(data) {
  if (data.autoEtfVerified) {
    const weight = Number.isFinite(Number(data.autoEtfHoldingWeight)) ? `，占净值${Number(data.autoEtfHoldingWeight).toFixed(2)}%` : "";
    const rank = data.autoEtfHoldingRank ? `第${data.autoEtfHoldingRank}大持仓` : "真实持仓";
    const date = data.autoEtfReportDate ? `，${data.autoEtfReportDate}` : "";
    return `已验证：${rank}${weight}${date}`;
  }
  return "未查到真实持仓，使用候选ETF";
}

function indexReason(reason) {
  return { "STAR Market stock": "科创板", "ChiNext stock": "创业板", "Shenzhen stock": "深市", "Beijing Stock Exchange stock": "北交所", "Shanghai stock": "沪市" }[reason] || "自动匹配";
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
  const number = Number(value);
  if (!Number.isFinite(number)) return "--";
  return `${number >= 0 ? "+" : ""}${number.toFixed(2)}%`;
}

function formatMoney(value) {
  const number = Number(value);
  if (!Number.isFinite(number)) return "--";
  if (Math.abs(number) >= 100000000) return `${(number / 100000000).toFixed(2)}亿`;
  if (Math.abs(number) >= 10000) return `${(number / 10000).toFixed(2)}万`;
  return number.toFixed(0);
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (char) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#039;" }[char]));
}

function makeDemoQuote(code) {
  return { code, name: code === "600519" ? "演示个股" : "演示标的", price: 100, pctChange: 1.2, amount: 100000000 };
}

function demoSeries(base, volatility, drift, amount) {
  const rows = [];
  let close = base;
  for (let i = 0; rows.length < 180; i++) {
    const date = new Date(2026, 0, 2 + i);
    if ([0, 6].includes(date.getDay())) continue;
    const wave = Math.sin(rows.length / 8) * volatility;
    const next = Math.max(close * drift + wave, 0.01);
    rows.push({ date: date.toISOString().slice(0, 10), open: close, close: next, high: Math.max(close, next) + volatility, low: Math.min(close, next) - volatility, volume: 100000 + rows.length * 1000, amount, pctChange: (next - close) / close * 100, turnover: 1 });
    close = next;
  }
  return rows;
}

function demoFlow() {
  return { source: "demo-flow", latest: { mainNet: 1 }, net20: 100000000, positiveDays20: 16 };
}
