# A股趋势判断台

一个基于“个股 + 自动行业ETF + 自动指数”的趋势判断网站。后端默认调用东方财富免费公开行情接口，前端只需要输入 6 位个股代码。

## 运行

```powershell
powershell -ExecutionPolicy Bypass -File .\server.ps1
```

打开 `http://localhost:4173`。

## API

```text
GET /api/analyze?symbol=600519
```

参数：

- `symbol`：6 位 A 股代码，必填
- `etf`：可选，手动覆盖自动匹配的行业 ETF
- `index`：可选，手动覆盖自动匹配的指数
- `demo=1`：使用本地演示数据

返回内容包括：

- `inputs.etf` / `inputs.index`：最终用于判断的自动 ETF 和指数代码
- `autoEtfCode` / `autoEtfName` / `autoEtfVerified`：自动匹配到的 ETF 信息
- `autoEtfHoldingRank` / `autoEtfHoldingWeight` / `autoEtfReportDate`：东方财富持仓页验证到的持仓排名、占净值比例、报告期
- `autoIndexCode` / `autoIndexName`：按市场自动匹配的指数信息
- 实时报价、日线、20/60 日均线、RSI、MACD、OBV、ADX
- 五类规则评分：中期趋势、主升浪、追高风险、假突破风险、趋势止盈

推荐列表：

```text
GET /api/recommendations?limit=5&scan=8
```

后端会扫描内置高流动性候选股池，对每只股票复用 `/api/analyze` 的趋势规则，并返回综合分靠前的个股及真实持仓验证过的 ETF。结果包含：

- `symbol` / `name`：推荐候选个股
- `etf` / `etfName`：对应 ETF
- `etfVerified`：ETF 是否在东方财富持仓页中真实持有该个股
- `etfHoldingRank` / `etfHoldingWeight`：持仓排名和占净值比例
- `score` / `decision`：趋势评分和判断

## 自动匹配逻辑

指数：

- 沪市主板：`000001`
- 深市主板：`399001`
- 创业板：`399006`
- 科创板：`000688`
- 北交所：`899050`

行业 ETF：

后端会请求东方财富/天天基金持仓明细 `FundArchivesDatas.aspx?type=jjcc`，逐只检查候选 ETF 的真实持仓表。只有持仓明细里出现输入的个股代码，才会标记 `autoEtfVerified=true` 并返回该 ETF。若网络或持仓接口不可用，会明确返回未验证状态。

## 数据源

默认适配东方财富公开接口：

- 报价：`push2.eastmoney.com/api/qt/stock/get`
- 日线：`push2his.eastmoney.com/api/qt/stock/kline/get`
- 资金流：`push2his.eastmoney.com/api/qt/stock/fflow/daykline/get`

如果资金流接口不可用，系统会用 ETF 涨跌和成交额推算资金强弱。工具用于研究和辅助决策，不构成投资建议。
