# Ruby on RAG - AI 知識庫問答應用程式

基於 Rails 8 開發的 RAG (Retrieval-Augmented Generation) 應用程式，使用 **[RubyLLM](https://github.com/alexrudall/ruby_llm)** 整合 OpenAI API，搭配 PostgreSQL pgvector 提供智慧文件檢索和對話功能。

## 目錄

- [關於本專案](#關於本專案)
- [主要功能](#主要功能)
- [使用到的技術](#使用到的技術)
- [開發環境設置](#開發環境設置)
- [環境變數設定](#環境變數設定)
- [RAG 工作原理](#rag-工作原理)
- [文件索引](#文件索引)
- [調整參數](#調整參數)

---

## 關於本專案

本專案是一個**教學與演示用途**的 RAG 應用程式，主要目標為：

### 專案目標
- **認識 Ruby 生態系支援**：展示使用 Ruby on Rails 及相關套件，實作完整 RAG 流程的可行性。
- **探索社群熱門 LLM 工具**：使用近期 Ruby 社群中討論度高的 [RubyLLM](https://github.com/alexrudall/ruby_llm) 套件。
- **實踐核心概念**：聚焦於 RAG 的核心技術（文件切塊、向量檢索、LLM 整合）。

### 專案範圍說明

考量教學時間與主題聚焦，本專案**不包含**以下內容：

- **Production Ready 考量**：未處理生產環境的效能改善、錯誤處理、監控、安全性等議題
- **部署設定**：不涵蓋部署到雲端平台的相關設定與最佳實踐
- **UI/UX 設計**：介面以功能展示為主，未進行使用者體驗優化
- **雲端儲存整合**：目前僅使用 ActiveStorage 本地儲存，未配置 S3/Azure/GCS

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
- Token 預算管理（避免超出 context window）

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

專案已安裝 Rails 8 的 Solid 家族 以取代 Redis，但目前開發環境（development）尚未切換至正式配置，而是維持輕量的記憶體模式：

- Solid Queue（工作佇列）：目前使用 adapter: async。任務直接在本機記憶體執行，免開背景程序，但重啟 Server 任務會遺失。
- Solid Cache（快取）：尚未正式啟用，目前本機仍沿用 Rails 預設的記憶體或檔案快取。
- Solid Cable（即時通訊）：目前使用 adapter: async。WebSocket 廣播在單一行程的記憶體內完成，尚未透過資料庫轉發。

### 開發工具
- **Docker** + **Docker Compose**
- **VS Code Dev Container**
- **pgAdmin** 4（資料庫管理）

---

## 開發環境設置

### 前置需求

- Docker Desktop
- VS Code（推薦）+ Dev Containers 擴充功能

### 服務架構

專案使用 Docker Compose 管理以下服務：

#### 1. Application (Ruby on Rails)
- **容器名稱**：`local-dev-ruby-on-rag`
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
- **登入資訊**：請查看 `.devcontainer/.env.infra` 中的 `PGADMIN_DEFAULT_EMAIL` 和 `PGADMIN_DEFAULT_PASSWORD`
- **自動配置**：PostgreSQL 連線會在啟動時自動建立，無需手動設定

### 快速開始

#### 1. 複製應用程式環境變數

```bash
cp .env.example .env

# 編輯 .env 設定 OpenAI API Key
# OPENAI_API_KEY=sk-...
```

> **提示**：資料庫和 pgAdmin 的設定已經預先配置好（`.devcontainer/.env.infra` 和 `docker-compose.override.yml`），無需手動設置。如需調整 UID/GID 或資料庫密碼，可直接編輯這些檔案。

#### 2. 在 VS Code 中開啟

```bash
# 用 VS Code 開啟專案
code .

# VS Code 會提示「在 Dev Container 中重新開啟」
# 點擊「Reopen in Container」
```

Dev Container 會自動：
- 啟動 PostgreSQL 資料庫（含 pgvector 擴充）
- 啟動 pgAdmin（已預先配置連線）
- 建立應用程式資料庫（`ruby_on_rag`）

#### 3. 安裝相依套件

Dev Container 啟動後，在終端機執行：

```bash
bundle install
```

#### 4.初始化資料表

**如果是全新的資料庫（第一次設定）**：

```bash
bin/rails db:schema:load
```

**如果資料庫已經存在（例如：git pull 新的 migration 檔後）**：

```bash
bin/rails db:migrate
```

> **說明**：
> - `db:schema:load`：直接載入完整的資料表結構，適用於全新環境的初始化，速度較快
> - `db:migrate`：逐步執行尚未執行的 migration 檔案，適用於已有資料庫的更新，可保留現有資料

#### 5. 啟動開發伺服器

```bash
bin/dev
```

這會同時啟動：
- Rails server (http://localhost:33000)
- Tailwind CSS watcher
- Solid Queue worker（背景任務處理器）

> **提示**：確保所有服務都正常啟動。如果遇到問題，可以查看終端輸出或 `log/development.log`。

#### 6. 存取應用程式

- **應用程式**：http://localhost:33000
- **pgAdmin**：http://localhost:30080
  - 登入資訊請查看 `.devcontainer/.env.infra`
  - **資料庫連線已自動配置**，登入後即可在左側看到「ruby_on_rag_postgres」伺服器

---

## 環境變數設定

環境變數的完整說明請參考 [.env.example](.env.example) 檔案。

### 快速設定步驟

1. **複製範例檔案**
   ```bash
   cp .env.example .env
   ```

2. **設定必要參數**
   ```bash
   # 編輯 .env 檔案
   # 最重要的是設定 OpenAI API Key
   OPENAI_API_KEY=sk-your-api-key-here

   # 設定知識庫領域（選用，會影響系統提示詞）
   KNOWLEDGE_BASE_DOMAIN=台灣美食文化
   ```

3. **其他參數使用預設值即可**
   - 資料庫設定：已針對 Docker 環境配置好
   - 檢索參數：預設值適合大多數情境
   - 需要時可參考 .env.example 的註解進行調整

### 重要參數說明

| 參數 | 預設值 | 說明 |
|-----|-------|------|
| `OPENAI_API_KEY` | (必填) | OpenAI API 金鑰 |
| `DEFAULT_DOCUMENT_LANGUAGE` | zh | 文件預設語言（zh, en, ja, ko, es, fr, de） |
| `CHUNK_SIZE` | 1500 | 每個文件切塊的最大 token 數 |
| `TOP_K_RESULTS` | 7 | 檢索回傳的結果數量 |
| `SIMILARITY_THRESHOLD` | 0.4 | 相似度門檻（越高越嚴格） |
| `TOOL_TRIGGER_THRESHOLD` | 0.6 | 觸發 LLM 工具搜尋的門檻 |

詳細的參數說明、調整建議和使用情境請參考 [.env.example](.env.example)。

---

## RAG 工作原理

### 問答流程

1. **使用者提問**
2. **初始向量檢索**
   - 將問題轉換成 embedding
   - 在 pgvector 中搜尋相似文件片段
   - 回傳 TOP_K_RESULTS 個最相關結果

3. **品質評估**
   - 檢查最高相似度分數
   - 如果分數 < TOOL_TRIGGER_THRESHOLD：進入步驟 4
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
- 速度快
- 可能回傳語義相似但內容重複的結果

#### MMR 多樣性搜尋（選用）
- 平衡相關性與多樣性
- 減少重複內容
- 計算量較大
- 透過 `USE_MMR=true` 啟用

---

## 文件索引

### 切塊策略

使用 `Rag::MarkdownChunker` 處理文件：

1. **結構解析**
   - 識別 Markdown 標題階層（# ## ### ...）
   - 保留完整的 Section 路徑

2. **文本切塊**
   - 以段落為單位切分
   - 使用 pragmatic_segmenter 進行語言感知的句子切分
   - 支援多語言（中文、英文、日文、韓文等）
   - 保持段落完整性
   - Token 數量控制在 CHUNK_SIZE 以內
   - 相鄰 chunk 之間有 CHUNK_OVERLAP 重疊

3. **Metadata 保留**
   - 檔案名稱
   - 文件語言
   - Section 階層路徑
   - Chunk 索引
   - Token 數量

### 向量化與儲存

```ruby
# 1. 文件切塊（支援語言參數）
language = document.language || "zh"
chunker = Rag::MarkdownChunker.new(language: language)
chunks = chunker.chunk_document(content, filename)

# 2. 批次生成 embedding
embeddings = Rag::EmbeddingService.new.embed_batch(chunks)

# 3. 儲存到 PostgreSQL + pgvector
chunks.each_with_index do |chunk, i|
  DocumentChunk.create!(
    document: document,
    content: chunk[:content],
    embedding: embeddings[i],
    heading_path: chunk[:heading_path],
    chunk_index: chunk[:chunk_index],
    metadata: chunk[:metadata]
  )
end
```

---

## 調整參數

環境變數可以針對不同使用情境進行調整，詳細說明請參考 [.env.example](.env.example)。

### 常見調整情境

#### 提高檢索精確度（減少雜訊）
適合：知識庫內容豐富，想要只看到高度相關的結果

```bash
SIMILARITY_THRESHOLD=0.6       # 提高門檻
TOOL_TRIGGER_THRESHOLD=0.75
TOP_K_RESULTS=5                # 減少回傳數量
```

#### 提高檢索涵蓋率（擴大搜尋範圍）
適合：知識庫內容較少，或問題可能有多種相關答案

```bash
SIMILARITY_THRESHOLD=0.3       # 降低門檻
TOOL_TRIGGER_THRESHOLD=0.5
TOP_K_RESULTS=10               # 增加回傳數量
USE_MMR=true                   # 啟用多樣性搜尋
```

#### 改善結果多樣性（避免重複內容）
適合：想要看到不同面向的資訊

```bash
USE_MMR=true
MMR_LAMBDA=0.5                 # 平衡相關性與多樣性
MMR_FETCH_K=30                 # 增加候選集
```

#### 調整 LLM 回答風格

```bash
OPENAI_TEMPERATURE=1.0         # 更有創意（0.0-2.0，預設 0.7）
OPENAI_MAX_TOKENS=3000         # 更長的回答（預設 2000）
```

更多參數說明和使用建議請參考 [.env.example](.env.example) 中的詳細註解。

---

## 專案結構

```
.
├── app/
│   ├── controllers/          # 控制器
│   ├── jobs/                 # 背景任務
│   │   ├── chat_response_job.rb
│   │   ├── chat_with_doc_response_job.rb
│   │   └── document_index_job.rb
│   ├── models/               # 資料模型
│   │   ├── chat.rb
│   │   ├── message.rb
│   │   ├── document.rb
│   │   └── document_chunk.rb
│   ├── services/rag/         # RAG 核心服務
│   │   ├── context_formatter.rb      # 上下文格式化
│   │   ├── document_indexer.rb       # 文件索引器
│   │   ├── embedding_service.rb      # Embedding 服務
│   │   ├── markdown_chunker.rb       # Markdown 切塊器
│   │   ├── token_budget_manager.rb   # Token 預算管理器
│   │   └── vector_retriever.rb       # 向量檢索器
│   ├── tools/                # LLM 工具
│   │   └── document_search.rb        # 文件搜尋工具
│   └── views/                # 視圖
├── config/
│   ├── database.yml          # 資料庫設定
│   ├── queue.yml            # Solid Queue 設定
│   ├── storage.yml          # ActiveStorage 設定
│   └── cable.yml            # ActionCable 設定
├── db/
│   ├── migrate/             # 資料庫 migrations
│   └── schema.rb            # 資料庫 schema
├── storage/                 # ActiveStorage 本地儲存目錄
├── .devcontainer/           # Dev Container 設定
│   ├── docker-compose.yml
│   ├── docker-compose.override.example.yml
│   ├── Dockerfile
│   ├── init-db.sql
│   └── .env.infra
├── .env.example             # 環境變數範例
├── Gemfile                  # Ruby 相依套件
└── README.md               # 本文件
```

---

## 授權

MIT License
