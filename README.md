# unionid.calcit

在线浏览源码：<a href="https://repo.calcit-lang.org/calcit-viewer/?repo=calcit-lang/unionid.calcit" target="_blank" rel="noopener noreferrer">Calcit Viewer</a>。

面向 `worktools/unionid` HTTP v1 数据协议（`POST /v1/query` 与 `GET /v1/health`）的纯 Static-Core Calcit 名义类型客户端库。全库保持 100% `full` 静态类型覆盖、零 `Dynamic` 与零 `@calcit/procs` 依赖，支持在 Native、JavaScript 与 WASM/WASI 后端共享同一套无损协议编解码，并通过标准 WASI 有界出站接口 `calcit:http/upstream@0.1.0` 访问具名 `unionid` 服务。

## 模块状态与契约边界

- **状态**：`experimental`（`0.1.0`）
- **工具链与兼容矩阵**：
  - Calcit CLI：`>=0.80.5`（零 `@calcit/procs` 依赖，`deps.cirru` 无外部模块依赖）
  - 数据协议：`unionid` Protocol v1（`POST /v1/query`、`GET /v1/health`）
  - WASI 出站传输：`calcit:http/upstream@0.1.0`（`send-to`，由宿主环境变量 `CALCIT_HTTP_UPSTREAMS` 白名单授权）
  - 验证后端：`native`、`js`、`wasm`（定义级 `:tests` 三后端一致回放）与 `calcit wasi --world http` 组件编译检查
- **职责**：
  - `unionid.wire`：`UnidValue` 与 `JsonValue` 之间的无损 v1 编解码（64 位 `i64` 十进制字符串、有限 `f64` 字符串、显式区分 `null` 与 `Option :none`、`list`/`tuple`/`record`/`variant`/`named`）及按列类型提取器（自动剥离服务端 catalog 返回的 `:named` 包装）。
  - `unionid.protocol`：`UnidRequest`、`UnidResponse`、`UnidError`、`PageDirection`/`PageSpec`/`PageInfo`、`SchemaIdentity`、`IdempotencyInfo`、`ColumnMeta`、`HealthStatus` 名义结构与 JSON 编解码。
  - `unionid.wasi`：基于 `calcit:http/upstream@0.1.0` `send-to` 的有界同步客户端配置 `UnidClientConfig`、`execute`（`POST /v1/query`）与 `health`（`GET /v1/health`），统一收敛 Bearer 鉴权、`401`/`4xx`/`5xx` 及 `UpstreamErr`。
- **非职责**：
  - 不内置 SQL/查询 AST 拼接器；查询源码保持 `unionid` 原生文本并由 `$param` 进行 AST 级类型绑定。
  - 不负责连接池、裸 TCP/Socket、TLS 证书管理或 `POST /v1/stream` NDJSON 流式长连接消费。
- **上游契约 Source of Truth**：`worktools/unionid` 的 `docs/PROTOCOL.md` 与 `docs/HTTP.md`。

## 快速上手

### 1. 构造无损参数、幂等写入与分页请求

```cirru
ns demo.query $ :require
  unionid.wire :refer $ unid-int unid-int-str unid-text unid-record unid-unit-variant row-int-str row-text row-variant UnidVariant
  unionid.protocol :refer $ query-request with-param with-idempotency-key with-page page-forward next-page-spec encode-request decode-response

let
    todo-row $ unid-record $ {}
      |id $ unid-int-str |9007199254740993
      |title $ unid-text "|ship WASI client"
      |status $ unid-unit-variant |Inbox
    write-req $ -> (query-request |todo-42 "|insert todos $row\nreturning") (with-param |row todo-row) (with-idempotency-key |create-todo-42)
    wire-body $ encode-request write-req
    sample-resp "|{\"version\":1,\"request_id\":\"todo-42\",\"ok\":true,\"message\":\"1 row(s)\",\"columns\":[{\"name\":\"id\",\"ty\":\"int\"},{\"name\":\"title\",\"ty\":\"text\"},{\"name\":\"status\",\"ty\":\"TodoStatus\"}],\"rows\":[{\"id\":{\"type\":\"int\",\"value\":\"9007199254740993\"},\"title\":{\"type\":\"text\",\"value\":\"ship WASI client\"},\"status\":{\"type\":\"named\",\"type_id\":\"9\",\"value\":{\"type\":\"variant\",\"name\":\"Inbox\",\"variant_id\":\"16\",\"args\":[]}}}],\"page\":{\"limit\":50,\"direction\":\"forward\",\"snapshot_sequence\":\"12\",\"next_cursor\":\"u1.next.mac\",\"previous_cursor\":null,\"has_more\":true}}"
  assert= (.includes? wire-body |9007199254740993) true
  match (decode-response sample-resp)
    (:err err)
      assert= (:code err) |unexpected
    (:ok resp)
      match
        .first $ :rows resp
        (:none) (assert= true false)
        (:some row)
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

### 2. 在 WASI HTTP 服务中调用 `unionid.wasi`

在 `calcit wasi --world http` 微服务中引入 `unionid.wasi`，通过 `CALCIT_HTTP_UPSTREAMS=unionid=http://127.0.0.1:7879` 注入受控上游地址：

```cirru.no-check
ns app.handler $ :require
  unionid.wire :refer $ unid-int-str
  unionid.protocol :refer $ query-request with-param
  unionid.wasi :refer $ default-client-config with-bearer-token execute health

defn handle-request (req)
  let
      cfg $ with-bearer-token (default-client-config) |my-service-token
      q $ with-param (query-request |req-1 "|from todos\nfilter id == $id\nselect {id, title}") |id $ unid-int-str |9007199254740993
    match (execute cfg q)
      (:ok resp)
        Result :ok $ HttpResponse :status 200 :headers ([]) :body $ HttpBody :text (:message resp)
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
calcit calcit.cirru --check-only --ns unionid.wire --ns unionid.protocol --static-core
calcit calcit.cirru analyze weak-types --only coverage --summary-only
calcit calcit.cirru test --backend native,js,wasm --require-match
calcit calcit.cirru wasi --entry http-smoke --world http --check-only
calcit calcit.cirru docs format-md README.md --check
calcit calcit.cirru docs check-md README.md --failures-only
```

## 限制

- 当前版本仅覆盖 `unionid` Protocol v1 数据面（`POST /v1/query` 与 `GET /v1/health`），不包含 Protocol v2 扩展标量（UUID、date、timestamp、duration、decimal、bytes）与 `POST /v1/stream` NDJSON 流式帧消费。
- 超过 IEEE-754 53-bit 安全整数范围（`±9007199254740991`）的 `i64` 列必须使用 `unid-int-str` 构造并通过 `row-int-str` 读取，`row-safe-int` 对越界值返回 `Result :err`。
- `unionid.wasi` 依赖宿主提供 `calcit:http/upstream@0.1.0` 有界出站能力并通过 `CALCIT_HTTP_UPSTREAMS` 显式授权具名上游，单次请求与响应体受宿主及 `max-response-bytes` 上限约束。
