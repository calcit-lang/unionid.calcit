# unionid.calcit

在线浏览源码：<a href="https://repo.calcit-lang.org/calcit-viewer/?repo=calcit-lang/unionid.calcit" target="_blank" rel="noopener noreferrer">Calcit Viewer</a>。

面向 `worktools/unionid` HTTP v1 数据协议（`POST /v1/query` 与 `GET /v1/health`）的纯 Static-Core Calcit 名义类型客户端库。全库保持 100% `full` 静态类型覆盖、零 `Dynamic` 与零 `@calcit/procs` 依赖，支持在 Native、JavaScript 与 WASM/WASI 后端共享同一套无损协议编解码、行提取器、有界游标自动分页与内存级 Mock 单元测试后端，并通过标准 WASI 有界出站接口 `calcit:http/upstream@0.1.0` 访问具名 `unionid` 服务。

## 模块状态与契约边界

- **状态**：`experimental`（`0.5.0`）
- **工具链与兼容矩阵**：
  - Calcit CLI：`>=0.80.6`（零 `@calcit/procs` 依赖，`deps.cirru` 无外部模块依赖）
  - 数据协议：`unionid` Protocol v1（`POST /v1/query`、`GET /v1/health`）
  - WASI 出站传输：`calcit:http/upstream@0.1.0`（`send-to`，由宿主环境变量 `CALCIT_HTTP_UPSTREAMS` 白名单授权）
  - 验证后端：`native`、`js`、`wasm`（定义级 `:tests` 三后端一致回放）与 `calcit wasi --world http` 组件编译检查
- **职责**：
  - `unionid.wire`：`UnidValue` 与 `JsonValue` 之间的无损 v1 编解码（64 位 `i64` 十进制字符串、有限 `f64` 字符串、显式区分 `null` 与 `Option :none`、`list`/`tuple`/`record`/`variant`/`named`）、按列类型提取器（含可选列提取器 `row-opt-int`、`row-opt-float`、`row-opt-str`、`row-opt-bool` 与可选编码器 `unid-opt-int`、`unid-opt-float`、`unid-opt-bool`、`unid-opt-text`，自动剥离服务端 catalog 返回的 `:named` 包装）及批量解码器 `map-decode-rows`。
  - `unionid.protocol`：`UnidRequest`、`UnidResponse`、`UnidError`、`PageDirection`/`PageSpec`/`PageInfo`、`SchemaIdentity`、`IdempotencyInfo`、`ColumnMeta`、`HealthStatus` 名义结构与 JSON 编解码，支持 `query-request`、`script-request`（多语句按 `\n` 拼装为单事务原子脚本）、`with-param` / `with-params`（一次性批量绑定 `Map String UnidValue` 参数）、`take-page-clause`（1-based 闭区间 `take <start>..=<end>`）、`count-query-source`（固定生成合法 `aggregate { row_count = count }`）、`list-page-query-source`、`decode-count-response`，以及 `first-row`、`expect-single-row`（`0` 行返回 `:code |not_found`，多行返回 `:code |multiple_rows`）、`replayed-write?` 与有界分页聚合器 `collect-pages-with`（达到 `max-pages` 仍有后续页时返回 `:code |pagination_limit_exceeded`）。
  - `unionid.mock`：纯 Static-Core 内存测试存储 `UnidMockRule`、`UnidMockStore` 与构建器（`empty-mock-store`、`with-mock-rows`、`with-mock-response`、`with-mock-error`、`with-mock-cursor-response`、`with-mock-default-response`、`with-mock-healthy`、`with-mock-read-only`、`with-mock-replayed-key`、`mock-execute`、`mock-health`），自动回显 `:request-id` 并支持幂等重放与多页游标模拟。
  - `unionid.codegen`：纯 Static-Core `.unid` 声明式 Schema（`type Name = { ... }` / `struct Name { ... }`）与 `unionid schema describe` / `unionid schema check --format json` 解析器（`FieldScalar`、`FieldSpec`、`RecordSpec`、`parse-unid-type-defs`、`parse-schema-json`），自动完成数据库 `snake_case` 列名到 Calcit `:kebab-case` 字段名的确定性映射，零运行时反射生成 `defstruct`、`decode-*-row`（扁平 `let?` + 显式 `fn-type`）与 `encode-*-row` Cirru 源码（`gen-defstruct-cirru`、`gen-decode-row-cirru`、`gen-encode-row-cirru`、`gen-record-defs`、`gen-record-module-cirru`、`gen-wire-refer-cirru`），并提供 `unionid query describe` 静态契约与响应列元数据校验器（`QueryContract`、`parse-query-describe-json`、`validate-query-contract`、`validate-response-columns`）。
  - `unionid.wasi`：基于 `calcit:http/upstream@0.1.0` `send-to` 的有界同步客户端配置 `UnidClientConfig`、`execute`（`POST /v1/query`）与 `health`（`GET /v1/health`），统一收敛 Bearer 鉴权、`401`/`4xx`/`5xx` 及 `UpstreamErr`。
  - `unionid.client`：多态传输枚举 `UnidBackend`（`(:wasi UnidClientConfig)` 与 `(:mock UnidMockStore)`）及统一调用入口 `wasi-backend`、`mock-backend`、`execute-backend`、`execute-script`（单次往返执行多语句原子脚本与批量参数绑定）、`health-backend`、`collect-pages`、`next-id-from-table`、`db-count-rows`、`db-list-page`（强制附加 `take <start>..=<end>` 防止无界扫描），让业务层代码无需拉起外部 `unionid server` 即可在 `calcit test --backend native,js,wasm` 中执行纯函数单元测试。
- **非职责**：
  - 查询语句保持 `unionid` 原生文本并由 `$param` 进行 AST 级类型绑定，库内不提供查询文本拼接器。
  - 连接池、裸 TCP/Socket、TLS 证书管理与 `POST /v1/stream` NDJSON 流式长连接由宿主或专门流式适配器负责。
- **上游契约 Source of Truth**：`worktools/unionid` 的 `docs/PROTOCOL.md` 与 `docs/HTTP.md`。

## 快速上手

### 1. 构造无损参数、单行提取、幂等重放判定与分页请求

```cirru
ns demo.query $ :require
  unionid.wire :refer $ unid-int-str unid-text unid-record unid-unit-variant row-int-str row-text row-variant UnidVariant
  unionid.protocol :refer $ query-request with-param with-idempotency-key encode-request decode-response expect-single-row first-row replayed-write? next-page-spec

let
    todo-row $ unid-record $ {}
      |id $ unid-int-str |9007199254740993
      |title $ unid-text "|ship WASI client"
      |status $ unid-unit-variant |Inbox
    write-req $ -> (query-request |todo-42 "|insert todos $row\nreturning") (with-param |row todo-row) (with-idempotency-key |create-todo-42)
    wire-body $ encode-request write-req
    sample-resp "|{\"version\":1,\"request_id\":\"todo-42\",\"ok\":true,\"message\":\"1 row(s)\",\"columns\":[{\"name\":\"id\",\"ty\":\"int\"},{\"name\":\"title\",\"ty\":\"text\"},{\"name\":\"status\",\"ty\":\"TodoStatus\"}],\"rows\":[{\"id\":{\"type\":\"int\",\"value\":\"9007199254740993\"},\"title\":{\"type\":\"text\",\"value\":\"ship WASI client\"},\"status\":{\"type\":\"named\",\"type_id\":\"9\",\"value\":{\"type\":\"variant\",\"name\":\"Inbox\",\"variant_id\":\"16\",\"args\":[]}}}],\"idempotency\":{\"key\":\"create-todo-42\",\"digest\":\"sha256:abc\",\"replayed\":true,\"committed_sequence\":\"12\",\"durability\":\"durable\"},\"page\":{\"limit\":50,\"direction\":\"forward\",\"snapshot_sequence\":\"12\",\"next_cursor\":\"u1.next.mac\",\"previous_cursor\":null,\"has_more\":true}}"
  assert= (.includes? wire-body |9007199254740993) true
  match (decode-response sample-resp)
    (:err err)
      assert= (:code err) |unexpected
    (:ok resp)
      do
        assert=
          .some? $ first-row resp
          , true
        assert= (replayed-write? resp) true
        match (expect-single-row resp)
          (:err err)
            assert= (:code err) |unexpected
          (:ok row)
            do
              assert= (row-int-str row |id) (Result :ok |9007199254740993)
              assert= (row-text row |title) (Result :ok "|ship WASI client")
              assert= (row-variant row |status)
                Result :ok $ UnidVariant :name |Inbox :variant-id |16 :args $ []
              match (:page resp)
                (:none) (assert= true false)
                (:some pg)
                  assert=
                    .some? $ next-page-spec pg
                    , true
```

### 2. 使用 `unionid.mock` 与 `UnidBackend` 进行三后端纯函数单元测试与有界分页

业务函数接收 `UnidBackend` 后，生产环境传入 `(wasi-backend cfg)`，测试环境传入 `(mock-backend store)`，即可在 `native`、`js`、`wasm` 三后端直接运行 `:tests`：

```cirru
ns demo.mock-test $ :require
  unionid.wire :refer $ unid-int-str unid-text row-text
  unionid.protocol :refer $ ColumnMeta PageDirection PageInfo query-request with-idempotency-key with-page page-forward expect-single-row replayed-write?
  unionid.mock :refer $ empty-mock-store mock-response with-mock-rows with-mock-response with-mock-cursor-response with-mock-replayed-key with-response-page
  unionid.client :refer $ mock-backend execute-backend health-backend collect-pages

let
    cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |title :ty |text)
    r1 $ {}
      |id $ unid-int-str |101
      |title $ unid-text "|first page item"
    r2 $ {}
      |id $ unid-int-str |102
      |title $ unid-text "|second page item"
    p1 $ with-response-page
      mock-response cols $ [] r1
      PageInfo :limit 1 :direction (PageDirection :forward) :snapshot-sequence |5 :next-cursor (Some |cur-2) :previous-cursor None :has-more true
    p2 $ with-response-page
      mock-response cols $ [] r2
      PageInfo :limit 1 :direction (PageDirection :forward) :snapshot-sequence |5 :next-cursor None :previous-cursor (Some |cur-1) :has-more false
    store $ -> (empty-mock-store)
      with-mock-rows "|filter id == $id" cols $ [] r1
      with-mock-replayed-key |idem-101
      with-mock-response "|from tasks\nsort id" p1
      with-mock-cursor-response |cur-2 p2
    backend $ mock-backend store
    single-req $ with-idempotency-key (query-request |req-101 "|from tasks\nfilter id == $id") |idem-101
    paged-req $ with-page (query-request |req-list "|from tasks\nsort id") (page-forward 1)
  assert=
    .ok? $ health-backend backend
    , true
  match (execute-backend backend single-req)
    (:err err)
      assert= (:code err) |unexpected
    (:ok resp)
      do
        assert= (:request-id resp) |req-101
        assert= (replayed-write? resp) true
        match (expect-single-row resp)
          (:err err)
            assert= (:code err) |unexpected
          (:ok row)
            assert= (row-text row |title) (Result :ok "|first page item")
  assert=
    collect-pages backend paged-req $ assert-type 4 UInt32
    Result :ok $ [] r1 r2
```

### 3. 批量参数绑定与多语句原子脚本（`with-params` / `script-request` / `execute-script`）

使用 `with-params` 一次性合并 `Map String UnidValue` 参数，使用 `script-request` 或 `execute-script` 将多条语句按换行拼装并在单个 `POST /v1/query` 往返与单个原子写事务中提交（支持搭配 `expect affected == N` 守卫）：

```cirru
ns demo.script $ :require
  unionid.wire :refer $ unid-int-str unid-text row-text
  unionid.protocol :refer $ ColumnMeta expect-single-row script-request with-params with-idempotency-key
  unionid.mock :refer $ empty-mock-store with-mock-rows
  unionid.client :refer $ mock-backend execute-script

let
    cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |title :ty |text)
    row1 $ {}
      |id $ unid-int-str |7
      |title $ unid-text "|Welcome task"
    stmts $ [] "|insert users {id: $uid, name: $name}" "|insert many tasks [{id: $tid, title: $title}]" "|expect affected == 1"
    expected-script "|insert users {id: $uid, name: $name}\ninsert many tasks [{id: $tid, title: $title}]\nexpect affected == 1"
    params $ {}
      |uid $ unid-int-str |7
      |name $ unid-text |Ada
      |tid $ unid-int-str |7
      |title $ unid-text "|Welcome task"
    req $ -> (script-request |seed-7 stmts) (with-params params) (with-idempotency-key |seed-user-7)
    backend $ mock-backend $ with-mock-rows (empty-mock-store) expected-script cols ([] row1)
  assert= (:query req) expected-script
  match (execute-script backend |seed-7 stmts params)
    (:err err)
      assert= (:code err) |unexpected
    (:ok resp)
      match (expect-single-row resp)
        (:err err)
          assert= (:code err) |unexpected
        (:ok row)
          assert= (row-text row |title) (Result :ok "|Welcome task")
```

### 4. 可选列解码、行数统计、自增 ID 与有界分页查询（`row-opt-*` / `db-count-rows` / `next-id-from-table` / `db-list-page`）

使用 `row-opt-int` / `row-opt-str` / `row-opt-bool` 统一处理缺失列、`null` 与 `Option None`；使用 `db-count-rows` 生成合法的 `aggregate { row_count = count }` 计数查询；使用 `next-id-from-table` 查询 `max_id + 1`（空表返回 `1`）；使用 `db-list-page` 自动附加 1-based 闭区间 `take <start>..=<end>`，避免无界扫描触发 `E_RESPONSE_TOO_LARGE`：

```cirru
ns demo.page-helpers $ :require
  unionid.wire :refer $ empty-unid-map unid-int-str unid-text unid-bool unid-null unid-some row-opt-int row-opt-str row-opt-bool
  unionid.protocol :refer $ ColumnMeta expect-single-row take-page-clause count-query-source
  unionid.mock :refer $ empty-mock-store with-mock-rows
  unionid.client :refer $ mock-backend next-id-from-table db-count-rows db-list-page

let
    row $ {}
      |id $ unid-int-str |1
      |note $ unid-null
      |done $ unid-some $ unid-bool true
    cnt-cols $ [] $ ColumnMeta :name |row_count :ty |int
    max-cols $ [] $ ColumnMeta :name |max_id :ty |int
    task-cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |note :ty |text) (ColumnMeta :name |done :ty |bool)
    store $ -> (empty-mock-store)
      with-mock-rows "|from tasks\naggregate { row_count = count }" cnt-cols $ [] $ {}
        |row_count $ unid-int-str |12
      with-mock-rows "|from tasks\naggregate { max_id = max id }" max-cols $ [] $ {}
        |max_id $ unid-int-str |41
      with-mock-rows "|from tasks\nfilter status == $status\nsort {-id}\ntake 1..=50" task-cols $ [] row
    backend $ mock-backend store
    params $ {} $ |status (unid-text |open)
  assert= (take-page-clause 0 50) "|take 1..=50"
  assert= (count-query-source |tasks None) "|from tasks\naggregate { row_count = count }"
  assert=
    db-count-rows backend |cnt-1 |tasks None $ empty-unid-map
    Result :ok 12
  assert= (next-id-from-table backend |next-1 |tasks) (Result :ok 42)
  match
    db-list-page backend |page-0 |tasks (Some "|status == $status") (Some |{-id}) 0 50 params
    (:err err)
      assert= (:code err) |unexpected
    (:ok resp)
      match (expect-single-row resp)
        (:err err)
          assert= (:code err) |unexpected
        (:ok r)
          do
            assert= (row-opt-int r |id)
              Result :ok $ Some 1
            assert= (row-opt-str r |note) (Result :ok None)
            assert= (row-opt-bool r |done)
              Result :ok $ Some true
```

### 5. 使用 `unionid.codegen` 零反射生成 `defstruct` / 行编解码器并校验查询契约

从同一份 `.unid` 声明式 Schema（或 `unionid schema describe` JSON）生成带完整 `fn-type` 签名的 `defstruct`、`decode-*-row` 与 `encode-*-row` Cirru 定义，消除 WASI Web 应用中 `.unid` 表结构、Calcit 名义类型与手工行提取器之间的三处重复维护，并通过 `parse-query-describe-json` / `validate-query-contract` / `validate-response-columns` 在离线 CI 或单元测试中静态拦截列缺失与标量类型漂移：

```cirru
ns demo.codegen $ :require
  unionid.protocol :refer $ ColumnMeta
  unionid.codegen :refer $ parse-unid-type-defs gen-defstruct-cirru gen-decode-row-cirru gen-encode-row-cirru gen-wire-refer-cirru parse-query-describe-json validate-query-contract validate-response-columns

let
    unid-schema "|type Task = {\n  id: int\n  owner_username: text\n  detail: Option<text>\n  pending: bool\n  created_at_ms: int\n}\n"
    query-contract-json "|{\"version\":2,\"schema\":{\"revision\":\"1\",\"hash\":\"sha256:abc\"},\"query_digest\":\"sha256:def\",\"operation\":\"read\",\"canonical_source\":\"from tasks\\nfilter id == $id\\nselect {id, owner_username, detail, pending, created_at_ms}\\n\",\"parameters\":[{\"name\":\"id\",\"shape\":{\"kind\":\"int\",\"min\":\"-1\",\"max\":\"1\"}}],\"result\":{\"cardinality\":\"at_most_one\",\"affected_rows\":false,\"fields\":[{\"name\":\"id\",\"shape\":{\"kind\":\"int\",\"min\":\"-1\",\"max\":\"1\"}},{\"name\":\"owner_username\",\"shape\":{\"kind\":\"text\",\"encoding\":\"utf-8\"}},{\"name\":\"detail\",\"shape\":{\"kind\":\"option\",\"item\":{\"kind\":\"text\",\"encoding\":\"utf-8\"}}},{\"name\":\"pending\",\"shape\":{\"kind\":\"bool\"}},{\"name\":\"created_at_ms\",\"shape\":{\"kind\":\"int\",\"min\":\"-1\",\"max\":\"1\"}}]}}"
    resp-cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |owner_username :ty |text) (ColumnMeta :name |detail :ty "|option text") (ColumnMeta :name |pending :ty |bool) (ColumnMeta :name |created_at_ms :ty |int)
  match (parse-unid-type-defs unid-schema)
    (:err msg) (assert= msg |unexpected)
    (:ok specs)
      do
        assert= (gen-wire-refer-cirru specs) "|unionid.wire :refer $ UnidValue row-safe-int unid-int row-text unid-text row-opt-str unid-opt-text row-bool unid-bool"
        match (.get specs 0)
          (:none) (assert= true false)
          (:some task-spec)
            do
              assert= (gen-defstruct-cirru task-spec) "|defstruct Task (:id Number) (:owner-username String) (:detail (Option String)) (:pending Bool) (:created-at-ms Number)"
              assert=
                .includes? (gen-decode-row-cirru task-spec) "|owner-username $ row-text row |owner_username"
                , true
              assert=
                .includes? (gen-encode-row-cirru task-spec) "||owner_username $ unid-text (:owner-username record)"
                , true
              assert= (validate-response-columns task-spec resp-cols) (Result :ok true)
              match (parse-query-describe-json query-contract-json)
                (:err msg) (assert= msg |unexpected)
                (:ok contract)
                  assert= (validate-query-contract contract task-spec) (Result :ok true)
```

离线 CI 查询契约与内存回放门禁配方（无需启动常驻 `unionid server`）：

```bash
# 1. 离线校验 .unid Schema 并导出可移植 ADT JSON
unionid schema check --file db/schema.unid --format json
unionid schema describe --file db/schema.unid --output .calcit/snippets/schema.describe.json

# 2. 对每条静态查询绑定 Schema 并导出版本化契约 JSON
unionid query describe --schema db/schema.unid --file db/queries/get_task.unid --output .calcit/snippets/get_task.contract.json

# 3. 使用全新内存引擎执行建表 + 种子数据 + 原子脚本与查询回归（零外部服务依赖）
cat db/schema.unid db/ci_smoke.unid > .calcit/snippets/ci_verify.unid
unionid run --file .calcit/snippets/ci_verify.unid --format json
```

### 6. 在 WASI HTTP 服务中调用 `unionid.client` / `unionid.wasi`

在 `calcit wasi --world http` 微服务中通过 `wasi-backend` 包装 `UnidClientConfig`（或直接调用 `unionid.wasi/execute` 与 `unionid.wasi/health`），并由 `CALCIT_HTTP_UPSTREAMS=unionid=http://127.0.0.1:7879` 注入受控上游地址：

```cirru.no-check
ns app.handler $ :require
  unionid.wire :refer $ unid-int-str row-text
  unionid.protocol :refer $ query-request with-param expect-single-row
  unionid.wasi :refer $ default-client-config with-bearer-token
  unionid.client :refer $ wasi-backend execute-backend

defn handle-request (req)
  let
      backend $ wasi-backend $ with-bearer-token (default-client-config) |my-service-token
      q $ with-param (query-request |req-1 "|from todos\nfilter id == $id\nselect {id, title}") |id $ unid-int-str |9007199254740993
    match (execute-backend backend q)
      (:ok resp)
        match (expect-single-row resp)
          (:ok row)
            Result :ok $ HttpResponse :status 200 :headers ([]) :body $ HttpBody :text
              match (row-text row |title)
                (:ok title) title
                (:err msg) msg
          (:err err)
            Result :ok $ HttpResponse :status 404 :headers ([]) :body $ HttpBody :text (:code err)
      (:err err)
        Result :ok $ HttpResponse :status 502 :headers ([]) :body $ HttpBody :text (:code err)
```

启动示例：

```bash
unionid server --db app.redb --http-addr 127.0.0.1:7879 --no-tcp
calcit calcit.cirru wasi --entry http-smoke --world http --emit-path out
wasmtime serve -Scli=y --env CALCIT_HTTP_UPSTREAMS=unionid=http://127.0.0.1:7879 --addr 127.0.0.1:8080 out/program.wasm
```

## 验证与回归命令

```bash
calcit calcit.cirru edit format
git diff --exit-code -- calcit.cirru
calcit calcit.cirru --check-only --all-defs --include-tests --deny-migration-warnings
calcit calcit.cirru --check-only --ns unionid.wire --ns unionid.protocol --ns unionid.mock --ns unionid.codegen --static-core
calcit calcit.cirru analyze weak-types
calcit calcit.cirru analyze weak-types --only coverage --summary-only
calcit calcit.cirru test --backend native,js,wasm --require-match
calcit calcit.cirru wasi --entry http-smoke --world http --check-only
calcit calcit.cirru docs format-md README.md --check
calcit docs check-md README.md --dep ./ --failures-only
```

## 限制

- 当前版本仅覆盖 `unionid` Protocol v1 数据面（`POST /v1/query` 与 `GET /v1/health`），尚未包含 Protocol v2 扩展标量（UUID、date、timestamp、duration、decimal、bytes）与 `POST /v1/stream` NDJSON 流式帧消费。
- 超过 IEEE-754 53-bit 安全整数范围（`±9007199254740991`）的 `i64` 列必须使用 `unid-int-str` 构造并通过 `row-int-str` 读取，`row-safe-int` 对越界值返回 `Result :err`。
- `unionid.wasi`（以及 `UnidBackend :wasi` 分支）依赖宿主提供 `calcit:http/upstream@0.1.0` 有界出站能力并通过 `CALCIT_HTTP_UPSTREAMS` 显式授权具名上游，单次请求与响应体受宿主及 `max-response-bytes` 上限约束。
- `collect-pages-with` 与 `collect-pages` 仅跟随前向 `next-page-spec` 游标并在 `max-pages` 页数上限内累积行数据，超出页数上限仍有后续页时返回 `:code |pagination_limit_exceeded`。
