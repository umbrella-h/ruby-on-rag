# Ruby on RAG - AI 知識庫問答應用程式

基於 Rails 8 開發的 RAG (Retrieval-Augmented Generation) 應用程式，使用 **[RubyLLM](https://github.com/alexrudall/ruby_llm)** 整合 OpenAI API，搭配 PostgreSQL pgvector 提供智慧文件檢索和對話功能。

## 目錄

- [關於本專案](#關於本專案)
- [主要功能](#主要功能)
- [使用到的技術](#使用到的技術)
- [開發環境設置](#開發環境設置)
- [環境變數說明](#環境變數說明)
- [RAG 工作原理](#rag-工作原理)
- [專案結構](#專案結構)

---

## 關於本專案

本專案是一個**教學與演示用途**的 RAG 應用程式，主要目標為：

### 專案目標
- **認識 Ruby 生態系支援**：展示使用 Ruby on Rails 及相關套件，實作完整 RAG 流程的可行性。
- **探索社群熱門 LLM 工具**：使用近期 Ruby 社群中討論度高的 [RubyLLM](https://github.com/alexrudall/ruby_llm) 套件。
- **實踐核心概念**：聚焦於 RAG 的核心技術（文件切塊、向量檢索、LLM 整合）。

### 專案範圍說明

考量教學時間與主題聚焦，本專案**不包含**以下內容：

- **對話歷史截斷**：完整的對話歷史會隨著輪次增加一併送出，沒有 token budget 管理。長對話可能逼近模型的 context window 上限並增加 API 成本，正式產品需自行實作截斷策略（如滑動視窗、摘要壓縮等）
- **Prompt Injection 的進階議題**：本專案僅實作基礎 prompt，以展示 RAG 流程為主。Prompt Injection 安全性議題不在本次教學範疇內。
- **UI/UX 設計**：介面以基本功能展示為主，未進行使用者體驗改善。
- **部署設定**：不涵蓋部署到雲端平台的相關設定與最佳實踐。
- **雲端儲存整合**：目前僅使用 ActiveStorage 本地儲存，未配置 S3/Azure/GCS。

> 本專案適合作為學習 RAG 概念、Ruby LLM 整合的起點，若要用於正式產品，建議根據實際需求自行補強。

---

## 主要功能

### 智慧對話
- 根據上傳的文件內容回答問題
- 即時串流回應（使用 Turbo Streams）
- 完整的對話歷史記錄

### 文件管理
- 上傳 Markdown 文件到知識庫（透過 Web UI）
- 支援多語言文件（中文、英文、日文、韓文等）
- 自動文件切塊 (Chunking) 和索引
- 支援批次上傳和索引
- 支援文件重新索引
- 文件狀態追蹤（建立中、已索引、錯誤等）
- 使用 ActiveStorage 本地儲存

### 文本檢索
- 向量相似度搜尋（基於 pgvector）
- 支援 MMR (Maximal Marginal Relevance) 多樣性檢索
- 兩階段搜尋策略：
  1. 系統自動搜尋
  2. LLM 工具輔助搜尋（Agentic RAG with Function Calling，當初始結果品質不佳時）

### 來源追蹤
- 自動標記回答來源
- 顯示相關文件片段和相似度分數
- 完整的文件階層路徑（Section 資訊）
- 可追溯回原始文件

---

## 使用到的技術

### 後端框架
- **Ruby** 3.3.11
- **Rails** 8.1.3
- **PostgreSQL** 15 + **pgvector** 擴充功能
- **neighbor** gem（pgvector 整合）
- **Puma** Web Server
- **ActiveStorage**（本地檔案儲存）

### AI / ML
- **[RubyLLM](https://github.com/alexrudall/ruby_llm)** - 核心 LLM 整合框架
  - 統一的 LLM API 介面
  - Function Calling 工具整合
  - Streaming Response 即時回應
  - Rails 深度整合
  - 快速指令建立 AI 聊天介面）
- **OpenAI API**
  - 預設 GPT-4o-mini（對話生成）
  - 預設 text-embedding-3-small（文件向量化）
  - 支援 Function Calling
- **tiktoken_ruby** - Token 計算與管理
- **pragmatic_segmenter** - 多語言句子邊界切分

### 前端
- **Hotwire** (Turbo + Stimulus)
- **Tailwind CSS** 4
- **ImportMap** (JavaScript 管理)

### 背景任務

使用 Rails 8 的 Solid 家族，以 PostgreSQL 取代 Redis，所有狀態共用同一個 `ruby_on_rag` 資料庫：

- **Solid Queue**（工作佇列）：已啟用。排程分為 `high_priority`（聊天回應、Turbo broadcast）與 `default`（文件索引）兩個 queue，確保大量索引時聊天仍保持流暢。
- **Solid Cable**（即時通訊）：已啟用。WebSocket 廣播透過資料庫轉發，支援較大的訊息 payload。
- **Solid Cache**（快取）：尚未啟用，目前沿用 Rails 預設的記憶體快取。

### 開發工具
- **Docker** + **Docker Compose**
- **VS Code Dev Container**
- **pgAdmin** 4（資料庫管理）

---

## 開發環境設置

### 前置需求

- Docker
- VS Code + Dev Containers 擴充功能

### 服務架構

專案使用 Docker Compose 管理以下服務：

#### 1. Application (Ruby on Rails)
- **容器名稱**：`ruby-on-rag-development`
- **Port**：`33000` → 容器內 `3000`
- **說明**：主要的 Rails 應用程式

#### 2. PostgreSQL (with pgvector)
- **容器名稱**：`ruby-on-rag-postgres`
- **映像檔**：`pgvector/pgvector:pg15`
- **Port**：`35432` → 容器內 `5432`
- **說明**：PostgreSQL 資料庫，已啟用 pgvector 擴充功能
- **自動建立的資料庫**：
  - `ruby_on_rag`

#### 3. pgAdmin
- **容器名稱**：`ruby-on-rag-pgadmin`
- **映像檔**：`dpage/pgadmin4:latest`
- **Port**：`30080` → 容器內 `80`
- **網址**：http://localhost:30080
- **登入資訊**：請查看 `.env` 中的 `PGADMIN_DEFAULT_EMAIL` 和 `PGADMIN_DEFAULT_PASSWORD`
- **自動配置**：PostgreSQL 連線設定會在啟動時自動載入，登入後第一次連線需輸入資料庫密碼（`POSTGRES_PASSWORD`）

### 快速開始

#### 1. 複製設定檔

```bash
cp .env.example .env
```

接著編輯 `.env`：

```bash
# 必填：設定 OpenAI API Key
OPENAI_API_KEY=sk-...

# 視系統調整 UID/GID（查詢方式：執行 `id -u` 和 `id -g`）
# macOS 通常是 501/20，Linux 通常是 1000/1000
USER_UID=1000
USER_GID=1000
```

#### 2. 在 VS Code 中開啟

```bash
# 用 VS Code 開啟專案
code .
```

VS Code 通常會在右下角跳出「Reopen in Container」提示，點擊即可進入 Dev Container。

若提示沒有出現，可以手動觸發：按 `Cmd+Shift+P`（Windows/Linux 為 `Ctrl+Shift+P`）開啟指令面板，輸入 `Reopen in Container` 後按 Enter。

Dev Container 會自動：
- 啟動 PostgreSQL 資料庫（含 pgvector 擴充）
- 自動建立 `ruby_on_rag` 資料庫（透過 `POSTGRES_DB` 環境變數）
- 啟動 pgAdmin（已預先載入連線設定）

#### 3. 初始化並啟動

Dev Container 啟動後，在終端機執行：

```bash
bin/setup
```

這會依序執行：
- `bundle install`（安裝相依套件）
- `bin/rails db:prepare`（建立資料表，新環境載入 schema、舊環境跑 migration）
- `bin/rails ruby_llm:load_models`（拉取模型清單）
- `bin/dev`（啟動 Rails server、Tailwind CSS watcher、Solid Queue worker）

> **如果只需要啟動伺服器**：直接執行 `bin/dev` 即可。

> 各步驟的細節請參考 [bin/setup](bin/setup) 與 [bin/dev](bin/dev) 。

#### 7. 存取應用程式

- **應用程式**：http://localhost:33000
- **pgAdmin**：http://localhost:30080
  - 登入資訊請查看 `.env`（`PGADMIN_DEFAULT_EMAIL` / `PGADMIN_DEFAULT_PASSWORD`）
  - 登入後點擊左側展開 Servers，可以看到「ruby_on_rag_postgres」伺服器，第一次連線會跳出需輸入密碼 `POSTGRES_PASSWORD` 的對話框

### 如果需要重置環境

若需要重建開發環境，且**資料庫內的資料可以捨棄**，建議先執行以下指令停止並移除所有服務、並刪除 volume：
如此，重新啟動才會觸發資料庫建立、初始連線等初始化流程。

```bash
docker compose down -v
```

再確認 volume 已完全移除：

```bash
docker volume ls
```

---

## 環境變數說明

| 參數 | 預設值 | 說明 |
|-----|-------|------|
| `OPENAI_API_KEY` | (必填) | OpenAI API 金鑰 |
| `DEFAULT_DOCUMENT_LANGUAGE` | zh | 文件預設語言（zh, en, ja, ko, es, fr, de） |
| `CHUNK_SIZE` | 1500 | 每個文件切塊的最大 token 數 |
| `CHUNK_OVERLAP` | 64 | 相鄰 chunk 之間的重疊 token 數 |
| `TOP_K_RESULTS` | 7 | 檢索回傳的結果數量 |
| `SIMILARITY_THRESHOLD` | 0.4 | 相似度門檻（越高越嚴格） |
| `TOOL_TRIGGER_THRESHOLD` | 0.6 | 觸發 LLM 工具搜尋的門檻 |

詳細的參數說明、調整建議和使用情境請參考 [.env.example](.env.example)。

---

## 本專案 RAG 基本流程

### 問答流程

1. **使用者提問**
2. **初始向量檢索**
   - 將問題轉換成 embedding
   - 在 pgvector 中搜尋相似文件片段
   - 回傳 TOP_K_RESULTS 個最相關結果

3. **品質評估**
   - 檢查最高相似度分數
   - 如果完全沒找到結果：進入步驟 4
   - 如果分數 < TOOL_TRIGGER_THRESHOLD：進入步驟 4（附帶初步結果）
   - 如果分數 ≥ TOOL_TRIGGER_THRESHOLD：跳到步驟 5

4. **LLM 工具輔助搜尋（Agentic RAG）**（可選）
   - 使用 Function Calling 機制，讓 LLM 主動呼叫搜尋工具
   - LLM 分析初始結果品質並決定是否需要額外搜尋
   - 生成改良的搜尋關鍵字（Query Rewriting）
   - 約束執行額外搜尋次數
   - 合併所有搜尋結果

5. **生成回答**
   - LLM 根據檢索到的文件內容回答
   - **嚴格限制**：只能使用知識庫內容，不使用訓練資料
   - 標記來源文件

6. **顯示結果**
   - 串流輸出回答（使用 Turbo Streams）
   - 顯示參考來源和相似度分數

### 搜尋策略

#### 單純向量搜尋（預設）
- 根據餘弦相似度排序
- 速度相較快
- 可能回傳語義相似但內容重複的結果

#### MMR 多樣性搜尋（選用）
- 平衡相關性與多樣性
- 減少重複內容
- 計算量較大
- 透過 `USE_MMR=true` 啟用

---

## 專案結構

```
.
├── .devcontainer/            # VS Code Dev Container 設定
│   ├── devcontainer.json
│   └── Dockerfile
├── app/
│   ├── agents/               # RubyLLM Agent
│   │   └── chat_with_doc_agent.rb
│   ├── controllers/          # 控制器
│   ├── jobs/                 # 背景任務
│   │   ├── chat_response_job.rb          # RubyLLM 預設模式參考實作（未啟用）
│   │   ├── chat_with_doc_response_job.rb
│   │   └── index_document_job.rb
│   ├── models/               # 資料模型
│   │   ├── concerns/
│   │   │   ├── document/
│   │   │   │   ├── chunkable.rb      # 文件切塊邏輯
│   │   │   │   ├── embeddable.rb     # Embedding 向量化邏輯
│   │   │   │   └── indexable.rb      # 索引流程協調（組合 chunkable + embeddable）
│   │   │   └── document_chunk/
│   │   │       └── searchable.rb     # 向量檢索、結果格式化邏輯
│   │   ├── chat.rb
│   │   ├── document.rb
│   │   ├── document_chunk.rb
│   │   ├── message.rb
│   │   ├── model.rb                  # RubyLLM 模型清單快取
│   │   └── tool_call.rb              # Function Calling 工具呼叫記錄
│   ├── prompts/              # LLM Prompt 模板
│   │   └── chat_with_doc_agent/
│   │       └── instructions.txt.erb  # Agent 系統提示詞
│   ├── tools/
│   │   └── document_search.rb        # LLM Function Calling 工具
│   └── views/                # 視圖
├── config/
│   ├── initializers/
│   │   ├── rag_config.rb             # 載入 rag.yml 與 openai.yml 設定
│   │   └── ruby_llm.rb               # LLM 模型設定
│   ├── database.yml
│   ├── openai.yml            # OpenAI 模型與 API 設定
│   ├── queue.yml
│   ├── rag.yml               # RAG 參數設定（chunk size、top-k、相似度門檻等）
│   ├── storage.yml
│   └── cable.yml
├── db/
│   ├── migrate/
│   ├── schema.rb
│   ├── queue_schema.rb       # Solid Queue schema
│   ├── cable_schema.rb       # Solid Cable schema
│   └── cache_schema.rb       # Solid Cache schema（備用）
├── storage/                  # ActiveStorage 本地儲存目錄
├── docker-compose.yml        # Dev Container 服務定義（application / postgres / pgAdmin）
├── pgadmin-servers.json      # pgAdmin 連線預設設定
├── .env.example              # 環境變數範例
├── Gemfile
└── README.md
```

---

## 授權

MIT License
