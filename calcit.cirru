
{}
  :about "|Machine-generated snapshot. Do not edit directly — changes will be overwritten. Use `calcit query` to inspect and `calcit edit`/`calcit tree` to modify. Run `calcit docs agents --contract` before mutations; use `--full` for first orientation or changed contract digest. Manual edits must follow format and schema conventions, then run `calcit edit format`."
  :package |unionid
  :entries $ {}
    :default $ {}
      :description "|WASI HTTP incoming-handler smoke entry for unionid.wasi outbound composition"
      :init-fn 'unionid.main/main!
      :reload-fn 'unionid.main/reload!
      :target :native
      :feature-policy $ {} $ :dynamic :error
      :modules $ []
    :http-smoke $ {} (:init-fn 'unionid.http-smoke/handle-smoke) (:mode :native) (:reload-fn 'unionid.http-smoke/handle-smoke)
      :feature-policy $ {} $ :dynamic :error
      :modules $ []
  :files $ {}
    'unionid.client $ %{} 'FileEntry
      :defs $ {}
        'UnidBackend $ %{} 'CodeEntry
          :doc "|Polymorphic unionid execution backend dispatching either to WASI outbound HTTP or an in-memory pure Static-Core mock store."
          :code $ quote $ defenum UnidBackend (:wasi unionid.wasi/UnidClientConfig) (:mock unionid.mock/UnidMockStore)
          :schema $ quote EnumDef
        'collect-pages $ %{} 'CodeEntry
          :doc "|Execute a bounded paginated query across a UnidBackend up to max-pages using next-page-spec."
          :code $ quote $ defn collect-pages (backend req max-pages)
            collect-pages-with req max-pages $ fn (page-req) (execute-backend backend page-req)
          :schema $ quote $ Fn UnidBackend UnidRequest UInt32
            -> $ Result
              List $ Map String UnidValue
              , UnidError
          :tests $ [] $ %{} 'TestEntry (:name |backend-multi-page-and-max-pages-guard)
            :code $ quote $ do
              let
                  cols $ [] $ ColumnMeta :name |id :ty |int
                  r1 $ {} $ |id (unid-int-str |101)
                  r2 $ {} $ |id (unid-int-str |102)
                  r3 $ {} $ |id (unid-int-str |103)
                  p1-resp $ with-response-page
                    mock-response cols $ [] r1 r2
                    PageInfo :limit 2 :direction (PageDirection :forward) :snapshot-sequence |7 :next-cursor (Some |cur-p2) :previous-cursor None :has-more true
                  p2-resp $ with-response-page
                    mock-response cols $ [] r3
                    PageInfo :limit 2 :direction (PageDirection :forward) :snapshot-sequence |7 :next-cursor None :previous-cursor (Some |cur-p1) :has-more false
                  store $ -> (empty-mock-store) (with-mock-response "|from audit_logs" p1-resp) (with-mock-cursor-response |cur-p2 p2-resp)
                  backend $ mock-backend store
                  req $ with-page (query-request |audit-1 "|from audit_logs\nsort id") (page-forward 2)
                assert=
                  collect-pages backend req $ assert-type 5 UInt32
                  Result :ok $ [] r1 r2 r3
                match
                  collect-pages backend req $ assert-type 1 UInt32
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |pagination_limit_exceeded
                , true
        'db-count-rows $ %{} 'CodeEntry
          :doc "|Execute a valid Unionid count query ('aggregate { row_count = count }') with optional filter and bound parameters, decoding row_count safely."
          :code $ quote $ defn db-count-rows (backend req-id table filter-expr params)
            let
                query-src $ count-query-source table filter-expr
                req $ with-params (query-request req-id query-src) params
              match (execute-backend backend req)
                (:err err) (Result :err err)
                (:ok resp) (decode-count-response resp)
          :schema $ quote $ Fn UnidBackend String String (Option String) (Map String UnidValue)
            -> $ Result Number UnidError
          :tests $ [] $ %{} 'TestEntry (:name |count-rows-with-and-without-filter)
            :code $ quote $ do
              let
                  cols $ [] $ ColumnMeta :name |row_count :ty |int
                  q-all "|from tasks\naggregate { row_count = count }"
                  q-filtered "|from tasks\nfilter status == $status\naggregate { row_count = count }"
                  q-empty "|from archived\naggregate { row_count = count }"
                  store $ -> (empty-mock-store)
                    with-mock-rows q-all cols $ [] $ {}
                      |row_count $ unid-int-str |17
                    with-mock-rows q-filtered cols $ [] $ {}
                      |row_count $ unid-int-str |5
                    with-mock-rows q-empty cols $ empty-row-list
                  backend $ mock-backend store
                  params $ {} $ |status (unid-text |open)
                assert=
                  db-count-rows backend |cnt-all |tasks None $ empty-unid-map
                  Result :ok 17
                assert=
                  db-count-rows backend |cnt-open |tasks (Some "|status == $status") params
                  Result :ok 5
                assert=
                  db-count-rows backend |cnt-empty |archived None $ empty-unid-map
                  Result :ok 0
                , true
        'db-list-page $ %{} 'CodeEntry
          :doc "|Execute a bounded page query against a UnidBackend, always appending 'take <start>..=<end>' to prevent unbounded table scans."
          :code $ quote $ defn db-list-page (backend req-id table filter-expr sort-expr page limit params)
            let
                query-src $ list-page-query-source table filter-expr sort-expr page limit
                req $ with-params (query-request req-id query-src) params
              execute-backend backend req
          :schema $ quote $ Fn UnidBackend String String (Option String) (Option String) Number Number (Map String UnidValue)
            -> $ Result UnidResponse UnidError
          :tests $ [] $ %{} 'TestEntry (:name |bounded-page-queries)
            :code $ quote $ do
              let
                  cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |title :ty |text)
                  row0 $ {}
                    |id $ unid-int-str |1
                    |title $ unid-text "|Page 0 item"
                  row1 $ {}
                    |id $ unid-int-str |51
                    |title $ unid-text "|Page 1 item"
                  q-p0 "|from tasks\nfilter status == $status\nsort {-id}\ntake 1..=50"
                  q-p1 "|from tasks\nfilter status == $status\nsort {-id}\ntake 51..=100"
                  q-clamped "|from tasks\ntake 1..=1"
                  store $ -> (empty-mock-store)
                    with-mock-rows q-p0 cols $ [] row0
                    with-mock-rows q-p1 cols $ [] row1
                    with-mock-rows q-clamped cols $ [] row0
                  backend $ mock-backend store
                  params $ {} $ |status (unid-text |open)
                match
                  db-list-page backend |list-p0 |tasks (Some "|status == $status") (Some |{-id}) 0 50 params
                  (:err err)
                    assert= (:code err) |unexpected
                  (:ok resp)
                    do
                      assert= (:request-id resp) |list-p0
                      match (expect-single-row resp)
                        (:err err)
                          assert= (:code err) |unexpected
                        (:ok row)
                          assert= (row-text row |title) (Result :ok "|Page 0 item")
                match
                  db-list-page backend |list-p1 |tasks (Some "|status == $status") (Some |{-id}) 1 50 params
                  (:err err)
                    assert= (:code err) |unexpected
                  (:ok resp)
                    match (expect-single-row resp)
                      (:err err)
                        assert= (:code err) |unexpected
                      (:ok row)
                        assert= (row-text row |title) (Result :ok "|Page 1 item")
                match
                  db-list-page backend |list-clamped |tasks None None -1 0 $ empty-unid-map
                  (:err err)
                    assert= (:code err) |unexpected
                  (:ok resp)
                    assert=
                      .len $ :rows resp
                      , 1
                , true
        'dispatch-wasi-execute $ %{} 'CodeEntry
          :doc "|Target-aware WASI execute dispatch keeping defwasm-import out of non-WASI JavaScript test bundles."
          :code $ quote $ defmacro dispatch-wasi-execute (cfg-expr req-expr)
            if
              = (&get-calcit-running-mode) :js
              quasiquote $ let
                  _ ~cfg-expr
                  _ ~req-expr
                Result :err $ unid-error |E_UPSTREAM_UNSUPPORTED "|unionid.wasi outbound HTTP requires a WASI calcit:http/upstream@0.1.0 host; use UnidBackend :mock on JavaScript"
              quasiquote $ execute ~cfg-expr ~req-expr
          :schema $ quote $ Macro (Expr UnidClientConfig) (Expr UnidRequest)
            -> $ Expr $ Result UnidResponse UnidError
            :capabilities :platform-read
        'dispatch-wasi-health $ %{} 'CodeEntry
          :doc "|Target-aware WASI health dispatch keeping defwasm-import out of non-WASI JavaScript test bundles."
          :code $ quote $ defmacro dispatch-wasi-health (cfg-expr)
            if
              = (&get-calcit-running-mode) :js
              quasiquote $ let
                  _ ~cfg-expr
                Result :err $ unid-error |E_UPSTREAM_UNSUPPORTED "|unionid.wasi outbound HTTP requires a WASI calcit:http/upstream@0.1.0 host; use UnidBackend :mock on JavaScript"
              quasiquote $ health ~cfg-expr
          :schema $ quote $ Macro (Expr UnidClientConfig)
            -> $ Expr $ Result HealthStatus UnidError
            :capabilities :platform-read
        'execute-backend $ %{} 'CodeEntry
          :doc "|Execute a UnidRequest through a polymorphic UnidBackend (:wasi or :mock)."
          :code $ quote $ defn execute-backend (backend req)
            match backend
              (:wasi cfg) (dispatch-wasi-execute cfg req)
              (:mock store) (mock-execute store req)
          :schema $ quote $ Fn UnidBackend UnidRequest
            -> $ Result UnidResponse UnidError
          :tests $ [] $ %{} 'TestEntry (:name |polymorphic-mock-and-health-backend)
            :code $ quote $ do
              let
                  cols $ [] $ ColumnMeta :name |title :ty |text
                  row1 $ {} $ |title (unid-text "|ship unionid 0.2.0")
                  store $ -> (empty-mock-store)
                    with-mock-rows "|from releases" cols $ [] row1
                    with-mock-read-only true
                    with-mock-replayed-key |rel-0.2.0
                  backend $ mock-backend store
                  unhealthy-backend $ mock-backend $ with-mock-healthy store false
                  req $ with-idempotency-key (query-request |rel-req-1 "|from releases\nselect {title}") |rel-0.2.0
                assert= (health-backend backend)
                  Result :ok $ HealthStatus :version 1 :ok true :read-only true
                match (health-backend unhealthy-backend)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |E_UNAVAILABLE
                match (execute-backend backend req)
                  (:err err)
                    assert= (:code err) |unexpected
                  (:ok resp)
                    do
                      assert= (:request-id resp) |rel-req-1
                      assert= (replayed-write? resp) true
                      match (expect-single-row resp)
                        (:err err)
                          assert= (:code err) |unexpected
                        (:ok row)
                          assert= (row-text row |title) (Result :ok "|ship unionid 0.2.0")
                , true
        'execute-script $ %{} 'CodeEntry
          :doc "|Build a multi-statement atomic script UnidRequest with bound parameters and execute it through a UnidBackend in one roundtrip."
          :code $ quote $ defn execute-script (backend request-id statements params)
            execute-backend backend $ with-params (script-request request-id statements) params
          :schema $ quote $ Fn UnidBackend String (List String) (Map String UnidValue)
            -> $ Result UnidResponse UnidError
          :tests $ [] $ %{} 'TestEntry (:name |atomic-multi-statement-script-execution)
            :code $ quote $ do
              let
                  cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |title :ty |text)
                  row1 $ {}
                    |id $ unid-int-str |7
                    |title $ unid-text "|Welcome task"
                  stmts $ [] "|insert users {id: $uid, name: $name}" "|insert many tasks [{id: $tid, title: $title}]" "|expect affected == 1"
                  expected-query "|insert users {id: $uid, name: $name}\ninsert many tasks [{id: $tid, title: $title}]\nexpect affected == 1"
                  fail-stmts $ [] "|update accounts | filter id == $id | set balance = balance - $amount" "|expect affected == 1"
                  fail-query "|update accounts | filter id == $id | set balance = balance - $amount\nexpect affected == 1"
                  store $ -> (empty-mock-store)
                    with-mock-rows expected-query cols $ [] row1
                    with-mock-error fail-query $ unid-error |E_EXPECTATION "|expectation failed at statement 2"
                  backend $ mock-backend store
                  params $ {}
                    |uid $ unid-int-str |7
                    |name $ unid-text |Ada
                    |tid $ unid-int-str |7
                    |title $ unid-text "|Welcome task"
                  fail-params $ {}
                    |id $ unid-int-str |2
                    |amount $ unid-int-str |50
                match (execute-script backend |seed-7 stmts params)
                  (:err err)
                    assert= (:code err) |unexpected
                  (:ok resp)
                    do
                      assert= (:request-id resp) |seed-7
                      match (expect-single-row resp)
                        (:err err)
                          assert= (:code err) |unexpected
                        (:ok row)
                          do
                            assert= (row-int-str row |id) (Result :ok |7)
                            assert= (row-text row |title) (Result :ok "|Welcome task")
                match (execute-script backend |transfer-fail fail-stmts fail-params)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |E_EXPECTATION
                , true
        'health-backend $ %{} 'CodeEntry
          :doc "|Probe readiness status through a polymorphic UnidBackend (:wasi or :mock)."
          :code $ quote $ defn health-backend (backend)
            match backend
              (:wasi cfg) (dispatch-wasi-health cfg)
              (:mock store) (mock-health store)
          :schema $ quote $ Fn UnidBackend
            -> $ Result HealthStatus UnidError
        'mock-backend $ %{} 'CodeEntry
          :doc "|Wrap a UnidMockStore into a pure in-memory UnidBackend for multi-backend unit tests."
          :code $ quote $ defn mock-backend (store) (UnidBackend :mock store)
          :schema $ quote $ Fn UnidMockStore (-> UnidBackend)
        'next-id-from-table $ %{} 'CodeEntry
          :doc "|Execute 'from <table>\\naggregate { max_id = max id }' against a UnidBackend and return max_id + 1 (or 1 when the table is empty)."
          :code $ quote $ defn next-id-from-table (backend req-id table)
            let
                query-src $ str "|from " table "|\naggregate { max_id = max id }"
              match
                execute-backend backend $ query-request req-id query-src
                (:err err) (Result :err err)
                (:ok resp)
                  match (first-row resp)
                    (:none) (Result :ok 1)
                    (:some row)
                      match (.get row |max_id)
                        (:none)
                          Result :err $ unid-error |invalid_response "|missing row column 'max_id'"
                        (:some _)
                          match (row-opt-int row |max_id)
                            (:ok opt)
                              match opt
                                (:none) (Result :ok 1)
                                (:some max-id)
                                  Result :ok $ + max-id 1
                            (:err msg)
                              Result :err $ unid-error |invalid_response msg
          :schema $ quote $ Fn UnidBackend String String
            -> $ Result Number UnidError
          :tests $ [] $ %{} 'TestEntry (:name |next-id-empty-and-nonempty)
            :code $ quote $ do
              let
                  cols $ [] $ ColumnMeta :name |max_id :ty |int
                  expected-tasks "|from tasks\naggregate { max_id = max id }"
                  expected-empty "|from empty_tbl\naggregate { max_id = max id }"
                  expected-null "|from null_tbl\naggregate { max_id = max id }"
                  expected-none "|from none_tbl\naggregate { max_id = max id }"
                  expected-err "|from broken_tbl\naggregate { max_id = max id }"
                  store $ -> (empty-mock-store)
                    with-mock-rows expected-tasks cols $ [] $ {}
                      |max_id $ unid-int-str |41
                    with-mock-rows expected-empty cols $ empty-row-list
                    with-mock-rows expected-null cols $ [] $ {}
                      |max_id $ unid-null
                    with-mock-rows expected-none cols $ [] $ {}
                      |max_id $ unid-none
                    with-mock-error expected-err $ unid-error |E_QUERY "|table not found"
                  backend $ mock-backend store
                assert= (next-id-from-table backend |req-1 |tasks) (Result :ok 42)
                assert= (next-id-from-table backend |req-2 |empty_tbl) (Result :ok 1)
                assert= (next-id-from-table backend |req-3 |null_tbl) (Result :ok 1)
                assert= (next-id-from-table backend |req-4 |none_tbl) (Result :ok 1)
                match (next-id-from-table backend |req-5 |broken_tbl)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |E_QUERY
                , true
        'wasi-backend $ %{} 'CodeEntry
          :doc "|Wrap a UnidClientConfig into a production WASI UnidBackend."
          :code $ quote $ defn wasi-backend (cfg) (UnidBackend :wasi cfg)
          :schema $ quote $ Fn UnidClientConfig (-> UnidBackend)
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.client $ :require
          unionid.wire :refer $ UnidValue empty-unid-map row-int-str row-opt-int row-text unid-int-str unid-none unid-null unid-text
          unionid.protocol :refer $ ColumnMeta HealthStatus IdempotencyInfo PageDirection PageInfo UnidError UnidRequest UnidResponse collect-pages-with count-query-source decode-count-response empty-row-list expect-single-row first-row list-page-query-source page-forward query-request replayed-write? script-request take-page-clause unid-error with-idempotency-key with-page with-params
          unionid.mock :refer $ UnidMockRule UnidMockStore empty-mock-store mock-execute mock-health mock-response with-mock-cursor-response with-mock-default-response with-mock-error with-mock-healthy with-mock-read-only with-mock-replayed-key with-mock-response with-mock-rows with-response-page
          unionid.wasi :refer $ UnidClientConfig default-client-config execute health
    'unionid.codegen $ %{} 'FileEntry
      :defs $ {}
        'FieldScalar $ %{} 'CodeEntry
          :doc "|Supported declarative .unid scalar column types for Static-Core Calcit record and row-codec generation."
          :code $ quote $ defenum FieldScalar (:int) (:float) (:bool) (:text) (:bytes)
          :schema $ quote EnumDef
        'FieldSpec $ %{} 'CodeEntry
          :doc "|Typed column-to-struct field specification preserving both the snake_case database column key and the kebab-case Calcit struct field."
          :code $ quote $ defstruct FieldSpec (:column-name String) (:field-name String) (:scalar FieldScalar) (:optional? Bool)
          :schema $ quote StructDef
        'GeneratedDef $ %{} 'CodeEntry
          :doc "|Single generated Calcit definition artifact (:kind is defstruct, decode-row, or encode-row) ready for calcit edit def."
          :code $ quote $ defstruct GeneratedDef (:def-name String) (:kind String) (:cirru String)
          :schema $ quote StructDef
        'ParsedFieldType $ %{} 'CodeEntry
          :doc "|Parsed .unid scalar type and single-layer Option<T> flag."
          :code $ quote $ defstruct ParsedFieldType (:scalar FieldScalar) (:optional? Bool)
          :schema $ quote StructDef
        'QueryContract $ %{} 'CodeEntry
          :doc "|Static query contract decoded from unionid query describe JSON output for offline and unit-test schema/codec alignment verification."
          :code $ quote $ defstruct QueryContract (:operation String) (:cardinality String) (:query-digest String) (:canonical-source String) (:affected-rows? Bool)
            :parameters $ List QueryParamSpec
            :fields $ List QueryFieldSpec
          :schema $ quote StructDef
        'QueryFieldSpec $ %{} 'CodeEntry
          :doc "|Ordered result column entry from a unionid query describe contract."
          :code $ quote $ defstruct QueryFieldSpec (:column-name String) (:scalar FieldScalar) (:optional? Bool)
          :schema $ quote StructDef
        'QueryParamSpec $ %{} 'CodeEntry
          :doc "|Scalar parameter entry from a unionid query describe contract."
          :code $ quote $ defstruct QueryParamSpec (:name String) (:scalar FieldScalar) (:optional? Bool)
          :schema $ quote StructDef
        'RecordSpec $ %{} 'CodeEntry
          :doc "|Nominal record code-generation specification holding the PascalCase struct name, kebab-case codec prefix, and ordered FieldSpec list."
          :code $ quote $ defstruct RecordSpec (:struct-name String) (:record-prefix String)
            :fields $ List FieldSpec
          :schema $ quote StructDef
        'StrPair $ %{} 'CodeEntry
          :doc "|Nominal pair of strings used by deterministic .unid scanners."
          :code $ quote $ defstruct StrPair (:left String) (:right String)
          :schema $ quote StructDef
        'ascii-char-lower $ %{} 'CodeEntry
          :doc "|Convert a single ASCII uppercase character A-Z to a-z, leaving all other characters unchanged."
          :code $ quote $ defn ascii-char-lower (ch)
            if (ascii-upper? ch)
              char-from-code $ + (.get-char-code ch) 32
              , ch
          :schema $ quote $ Fn String (-> String)
        'ascii-digit? $ %{} 'CodeEntry
          :doc "|Return true when ch is a single ASCII digit 0-9."
          :code $ quote $ defn ascii-digit? (ch)
            if
              = (.len ch) 1
              let
                  code $ .get-char-code ch
                and (>= code 48) (<= code 57)
              , false
          :schema $ quote $ Fn String (-> Bool)
        'ascii-ident-char? $ %{} 'CodeEntry
          :doc "|Return true when ch is an ASCII identifier character [A-Za-z0-9_]."
          :code $ quote $ defn ascii-ident-char? (ch)
            or (ascii-upper? ch) (ascii-lower? ch) (ascii-digit? ch) (= ch |_)
          :schema $ quote $ Fn String (-> Bool)
        'ascii-lower? $ %{} 'CodeEntry
          :doc "|Return true when ch is a single ASCII lowercase letter a-z."
          :code $ quote $ defn ascii-lower? (ch)
            if
              = (.len ch) 1
              let
                  code $ .get-char-code ch
                and (>= code 97) (<= code 122)
              , false
          :schema $ quote $ Fn String (-> Bool)
        'ascii-upper? $ %{} 'CodeEntry
          :doc "|Return true when ch is a single ASCII uppercase letter A-Z."
          :code $ quote $ defn ascii-upper? (ch)
            if
              = (.len ch) 1
              let
                  code $ .get-char-code ch
                and (>= code 65) (<= code 90)
              , false
          :schema $ quote $ Fn String (-> Bool)
        'ascii-whitespace? $ %{} 'CodeEntry
          :doc "|Return true when ch is an ASCII whitespace character."
          :code $ quote $ defn ascii-whitespace? (ch)
            or (= ch "| ") (= ch "|\n") (= ch "|") (= ch "|\t")
          :schema $ quote $ Fn String (-> Bool)
        'decode-describe-record-fields $ %{} 'CodeEntry
          :doc "|Decode the fields JSON array of one portable record TypeDescription into RecordSpec."
          :code $ quote $ defn decode-describe-record-fields (struct-name fields-json)
            if (.empty? fields-json)
              Result :err $ str "|record '" struct-name "|' in schema JSON has no fields"
              loop
                  xs fields-json
                  acc $ empty-field-specs
                match (destruct-list xs)
                  (:none)
                    Result :ok $ record-spec struct-name acc
                  (:some item tail)
                    match item
                      (:object fobj)
                        match (require-json-string-field fobj |name)
                          (:err msg) (Result :err msg)
                          (:ok col-name)
                            match (require-json-object-field fobj |shape)
                              (:err msg) (Result :err msg)
                              (:ok shape-obj)
                                match (decode-shape-scalar shape-obj)
                                  (:err msg)
                                    Result :err $ str "|in record '" struct-name "|' field '" col-name "|': " msg
                                  (:ok parsed)
                                    recur tail $ .append acc $ field-spec col-name (:scalar parsed) (:optional? parsed)
                      _ $ Result :err "|field entry in schema describe JSON must be an object"
          :schema $ quote $ Fn String (List JsonValue)
            -> $ Result RecordSpec String
        'decode-local-sym $ %{} 'CodeEntry
          :doc "|Return a collision-free local binding symbol for a field inside decode-*-row."
          :code $ quote $ defn decode-local-sym (field-name)
            let
                reserved $ [] |row |let |let? |fn |fn-type |if |do |match |loop |recur |cond |true |false |nil |Result |Some |None
              if (.includes? reserved field-name) (str |field- field-name) field-name
          :schema $ quote $ Fn String (-> String)
        'decode-query-fields-json $ %{} 'CodeEntry
          :doc "|Decode the result.fields array of a unionid query describe JSON payload."
          :code $ quote $ defn decode-query-fields-json (fields-arr)
            loop
                xs fields-arr
                acc $ empty-query-fields
              match (destruct-list xs)
                (:none) (Result :ok acc)
                (:some item tail)
                  match item
                    (:object fobj)
                      let?
                          cname $ require-json-string-field fobj |name
                          shape-obj $ require-json-object-field fobj |shape
                          parsed $ decode-shape-scalar shape-obj
                        recur tail $ .append acc $ QueryFieldSpec :column-name cname :scalar (:scalar parsed) :optional? (:optional? parsed)
                    _ $ Result :err "|result field entry in query describe JSON must be an object"
          :schema $ quote $ Fn (List JsonValue)
            -> $ Result (List QueryFieldSpec) String
        'decode-query-params-json $ %{} 'CodeEntry
          :doc "|Decode the parameters array of a unionid query describe JSON payload."
          :code $ quote $ defn decode-query-params-json (params-arr)
            loop
                xs params-arr
                acc $ empty-query-params
              match (destruct-list xs)
                (:none) (Result :ok acc)
                (:some item tail)
                  match item
                    (:object pobj)
                      let?
                          pname $ require-json-string-field pobj |name
                          shape-obj $ require-json-object-field pobj |shape
                          parsed $ decode-shape-scalar shape-obj
                        recur tail $ .append acc $ QueryParamSpec :name pname :scalar (:scalar parsed) :optional? (:optional? parsed)
                    _ $ Result :err "|parameter entry in query describe JSON must be an object"
          :schema $ quote $ Fn (List JsonValue)
            -> $ Result (List QueryParamSpec) String
        'decode-shape-scalar $ %{} 'CodeEntry
          :doc "|Decode a unionid portable TypeShape JSON object into ParsedFieldType."
          :code $ quote $ defn decode-shape-scalar (shape-obj)
            let?
                kind $ require-json-string-field shape-obj |kind
              cond
                  = kind |int
                  Result :ok $ ParsedFieldType :scalar (FieldScalar :int) :optional? false
                (= kind |float)
                  Result :ok $ ParsedFieldType :scalar (FieldScalar :float) :optional? false
                (= kind |bool)
                  Result :ok $ ParsedFieldType :scalar (FieldScalar :bool) :optional? false
                (= kind |text)
                  Result :ok $ ParsedFieldType :scalar (FieldScalar :text) :optional? false
                (= kind |bytes)
                  Result :ok $ ParsedFieldType :scalar (FieldScalar :bytes) :optional? false
                (= kind |option)
                  let?
                      inner-obj $ require-json-object-field shape-obj |item
                      inner-kind $ require-json-string-field inner-obj |kind
                    cond
                        = inner-kind |int
                        Result :ok $ ParsedFieldType :scalar (FieldScalar :int) :optional? true
                      (= inner-kind |float)
                        Result :ok $ ParsedFieldType :scalar (FieldScalar :float) :optional? true
                      (= inner-kind |bool)
                        Result :ok $ ParsedFieldType :scalar (FieldScalar :bool) :optional? true
                      (= inner-kind |text)
                        Result :ok $ ParsedFieldType :scalar (FieldScalar :text) :optional? true
                      (= inner-kind |bytes)
                        Result :ok $ ParsedFieldType :scalar (FieldScalar :bytes) :optional? true
                      true $ Result :err $ str "|unsupported Option item shape kind '" inner-kind "|' in portable schema JSON"
                true $ Result :err $ str "|unsupported field shape kind '" kind "|' in portable schema JSON"
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result ParsedFieldType String
        'empty-field-specs $ %{} 'CodeEntry (:doc "|Return an empty typed List<FieldSpec>.")
          :code $ quote $ defn empty-field-specs ()
            assert-type ([]) (List FieldSpec)
          :schema $ quote $ Fn
            -> $ List FieldSpec
        'empty-generated-defs $ %{} 'CodeEntry (:doc "|Return an empty typed List<GeneratedDef>.")
          :code $ quote $ defn empty-generated-defs ()
            assert-type ([]) (List GeneratedDef)
          :schema $ quote $ Fn
            -> $ List GeneratedDef
        'empty-query-fields $ %{} 'CodeEntry (:doc "|Return an empty typed List<QueryFieldSpec>.")
          :code $ quote $ defn empty-query-fields ()
            assert-type ([]) (List QueryFieldSpec)
          :schema $ quote $ Fn
            -> $ List QueryFieldSpec
        'empty-query-params $ %{} 'CodeEntry (:doc "|Return an empty typed List<QueryParamSpec>.")
          :code $ quote $ defn empty-query-params ()
            assert-type ([]) (List QueryParamSpec)
          :schema $ quote $ Fn
            -> $ List QueryParamSpec
        'empty-record-specs $ %{} 'CodeEntry (:doc "|Return an empty typed List<RecordSpec>.")
          :code $ quote $ defn empty-record-specs ()
            assert-type ([]) (List RecordSpec)
          :schema $ quote $ Fn
            -> $ List RecordSpec
        'empty-str-list $ %{} 'CodeEntry (:doc "|Return an empty typed List<String>.")
          :code $ quote $ defn empty-str-list ()
            assert-type ([]) (List String)
          :schema $ quote $ Fn
            -> $ List String
        'field->calcit-type-cirru $ %{} 'CodeEntry
          :doc "|Render the Calcit type expression for a FieldSpec (e.g. Number or (Option String))."
          :code $ quote $ defn field->calcit-type-cirru (field)
            let
                base $ scalar->calcit-type $ :scalar field
              if (:optional? field) (str "|(Option " base "|)") base
          :schema $ quote $ Fn FieldSpec (-> String)
        'field->row-decoder-fn $ %{} 'CodeEntry
          :doc "|Select the zero-reflection unionid.wire column extractor function for a FieldSpec."
          :code $ quote $ defn field->row-decoder-fn (field)
            if (:optional? field)
              match (:scalar field)
                (:int) |row-opt-int
                (:float) |row-opt-float
                (:bool) |row-opt-bool
                (:text) |row-opt-str
                (:bytes) |row-opt-str
              match (:scalar field)
                (:int) |row-safe-int
                (:float) |row-float
                (:bool) |row-bool
                (:text) |row-text
                (:bytes) |row-text
          :schema $ quote $ Fn FieldSpec (-> String)
        'field->row-encoder-fn $ %{} 'CodeEntry
          :doc "|Select the zero-reflection unionid.wire scalar/optional constructor function for a FieldSpec."
          :code $ quote $ defn field->row-encoder-fn (field)
            if (:optional? field)
              match (:scalar field)
                (:int) |unid-opt-int
                (:float) |unid-opt-float
                (:bool) |unid-opt-bool
                (:text) |unid-opt-text
                (:bytes) |unid-opt-text
              match (:scalar field)
                (:int) |unid-int
                (:float) |unid-float
                (:bool) |unid-bool
                (:text) |unid-text
                (:bytes) |unid-text
          :schema $ quote $ Fn FieldSpec (-> String)
        'field-spec $ %{} 'CodeEntry
          :doc "|Construct a FieldSpec from a snake_case column name, automatically deriving its kebab-case Calcit struct field name."
          :code $ quote $ defn field-spec (column-name scalar optional?)
            FieldSpec :column-name column-name :field-name (snake->kebab column-name) :scalar scalar :optional? optional?
          :schema $ quote $ Fn String FieldScalar Bool (-> FieldSpec)
        'find-column-meta $ %{} 'CodeEntry
          :doc "|Look up a ColumnMeta entry in UnidResponse :columns by column name."
          :code $ quote $ defn find-column-meta (columns col-name)
            loop
                xs columns
              match (destruct-list xs)
                (:none) None
                (:some cm tail)
                  if
                    = (:name cm) col-name
                    Some cm
                    recur tail
          :schema $ quote $ Fn (List ColumnMeta) String
            -> $ Option ColumnMeta
        'find-query-field $ %{} 'CodeEntry (:doc "|Look up a QueryFieldSpec by column name.")
          :code $ quote $ defn find-query-field (fields col-name)
            loop
                xs fields
              match (destruct-list xs)
                (:none) None
                (:some qf tail)
                  if
                    = (:column-name qf) col-name
                    Some qf
                    recur tail
          :schema $ quote $ Fn (List QueryFieldSpec) String
            -> $ Option QueryFieldSpec
        'gen-decode-row-cirru $ %{} 'CodeEntry
          :doc "|Generate a flat, zero-reflection let? row decoder defn (decode-<prefix>-row) with explicit fn-type contract."
          :code $ quote $ defn gen-decode-row-cirru (spec)
            let
                fn-name $ str |decode- (:record-prefix spec) |-row
                struct-name $ :struct-name spec
                header-line $ str "|defn " fn-name "| (row)"
                type-line $ str "|  fn-type $ Fn (Map String UnidValue) (-> (Result " struct-name "| String))"
                binding-lines $ loop
                    xs $ :fields spec
                    acc $ empty-str-list
                  match (destruct-list xs)
                    (:none) acc
                    (:some f tail)
                      let
                          sym $ decode-local-sym $ :field-name f
                          dec-fn $ field->row-decoder-fn f
                          line $ str "|      " sym "| $ " dec-fn "| row |" $ :column-name f
                        recur tail $ .append acc line
                ctor-args $ loop
                    xs $ :fields spec
                    acc $ empty-str-list
                  match (destruct-list xs)
                    (:none) acc
                    (:some f tail)
                      let
                          sym $ decode-local-sym $ :field-name f
                        recur tail $ .append acc $ str |: (:field-name f) "| " sym
                ctor-expr $ if (.empty? ctor-args) (str "|(" struct-name "|)")
                  str struct-name "| " $ join-string ctor-args "| "
                body-line $ str "|    Result :ok $ " ctor-expr
                all-lines $ -> ([] header-line type-line "|  let?") (.concat binding-lines) (.append body-line)
              join-string all-lines "|\n"
          :schema $ quote $ Fn RecordSpec (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |deterministic-flat-let-decoder-and-reserved-sym)
            :code $ quote $ do
              let
                  src "|type Task = {\n  id: int\n  owner_username: text\n  detail: Option<text>\n  pending: bool\n  created_at_ms: int\n}"
                  expected "|defn decode-task-row (row)\n  fn-type $ Fn (Map String UnidValue) (-> (Result Task String))\n  let?\n      id $ row-safe-int row |id\n      owner-username $ row-text row |owner_username\n      detail $ row-opt-str row |detail\n      pending $ row-bool row |pending\n      created-at-ms $ row-safe-int row |created_at_ms\n    Result :ok $ Task :id id :owner-username owner-username :detail detail :pending pending :created-at-ms created-at-ms"
                  cell-spec $ record-spec |GridCell $ []
                    field-spec |row (FieldScalar :int) false
                    field-spec |weight (FieldScalar :float) true
                  expected-cell "|defn decode-grid-cell-row (row)\n  fn-type $ Fn (Map String UnidValue) (-> (Result GridCell String))\n  let?\n      field-row $ row-safe-int row |row\n      weight $ row-opt-float row |weight\n    Result :ok $ GridCell :row field-row :weight weight"
                match (parse-unid-type-defs src)
                  (:err msg) (assert= msg |unexpected)
                  (:ok specs)
                    match (.get specs 0)
                      (:none) (assert= true false)
                      (:some spec)
                        assert= (gen-decode-row-cirru spec) expected
                assert= (gen-decode-row-cirru cell-spec) expected-cell
                , true
        'gen-defstruct-cirru $ %{} 'CodeEntry
          :doc "|Generate deterministic Calcit defstruct Cirru source for a RecordSpec."
          :code $ quote $ defn gen-defstruct-cirru (spec)
            let
                field-parts $ loop
                    xs $ :fields spec
                    acc $ empty-str-list
                  match (destruct-list xs)
                    (:none) acc
                    (:some f tail)
                      recur tail $ .append acc $ str "|(:" (:field-name f) "| " (field->calcit-type-cirru f) "|)"
              if (.empty? field-parts)
                str "|defstruct " $ :struct-name spec
                str "|defstruct " (:struct-name spec) "| " $ join-string field-parts "| "
          :schema $ quote $ Fn RecordSpec (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |deterministic-defstruct-generation)
            :code $ quote $ do
              let
                  src "|type Task = {\n  id: int\n  owner_username: text\n  detail: Option<text>\n  pending: bool\n  created_at_ms: int\n}"
                match (parse-unid-type-defs src)
                  (:err msg) (assert= msg |unexpected)
                  (:ok specs)
                    match (.get specs 0)
                      (:none) (assert= true false)
                      (:some spec)
                        assert= (gen-defstruct-cirru spec) "|defstruct Task (:id Number) (:owner-username String) (:detail (Option String)) (:pending Bool) (:created-at-ms Number)"
                , true
        'gen-encode-row-cirru $ %{} 'CodeEntry
          :doc "|Generate a zero-reflection row encoder defn (encode-<prefix>-row) mapping kebab-case struct fields back to snake_case UnidValue map entries."
          :code $ quote $ defn gen-encode-row-cirru (spec)
            let
                fn-name $ str |encode- (:record-prefix spec) |-row
                struct-name $ :struct-name spec
                header-line $ str "|defn " fn-name "| (record)"
                type-line $ str "|  fn-type $ Fn " struct-name "| (-> (Map String UnidValue))"
                entry-lines $ loop
                    xs $ :fields spec
                    acc $ empty-str-list
                  match (destruct-list xs)
                    (:none) acc
                    (:some f tail)
                      let
                          enc-fn $ field->row-encoder-fn f
                          line $ str "|    |" (:column-name f) "| $ " enc-fn "| (:" (:field-name f) "| record)"
                        recur tail $ .append acc line
                all-lines $ if (.empty? entry-lines) ([] header-line type-line "|  empty-unid-map")
                  .concat ([] header-line type-line "|  {}") entry-lines
              join-string all-lines "|\n"
          :schema $ quote $ Fn RecordSpec (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |deterministic-encoder-generation)
            :code $ quote $ do
              let
                  src "|type Task = {\n  id: int\n  owner_username: text\n  detail: Option<text>\n  pending: bool\n  created_at_ms: int\n}"
                  expected "|defn encode-task-row (record)\n  fn-type $ Fn Task (-> (Map String UnidValue))\n  {}\n    |id $ unid-int (:id record)\n    |owner_username $ unid-text (:owner-username record)\n    |detail $ unid-opt-text (:detail record)\n    |pending $ unid-bool (:pending record)\n    |created_at_ms $ unid-int (:created-at-ms record)"
                match (parse-unid-type-defs src)
                  (:err msg) (assert= msg |unexpected)
                  (:ok specs)
                    match (.get specs 0)
                      (:none) (assert= true false)
                      (:some spec)
                        assert= (gen-encode-row-cirru spec) expected
                , true
        'gen-record-defs $ %{} 'CodeEntry
          :doc "|Emit ordered GeneratedDef items (defstruct, decode-*-row, encode-*-row) for each RecordSpec."
          :code $ quote $ defn gen-record-defs (specs)
            loop
                xs specs
                acc $ empty-generated-defs
              match (destruct-list xs)
                (:none) acc
                (:some spec tail)
                  let
                      struct-def $ GeneratedDef :def-name (:struct-name spec) :kind |defstruct :cirru $ gen-defstruct-cirru spec
                      dec-def $ GeneratedDef :def-name
                        str |decode- (:record-prefix spec) |-row
                        , :kind |decode-row :cirru $ gen-decode-row-cirru spec
                      enc-def $ GeneratedDef :def-name
                        str |encode- (:record-prefix spec) |-row
                        , :kind |encode-row :cirru $ gen-encode-row-cirru spec
                    recur tail $ -> acc (.append struct-def) (.append dec-def) (.append enc-def)
          :schema $ quote $ Fn (List RecordSpec)
            -> $ List GeneratedDef
        'gen-record-module-cirru $ %{} 'CodeEntry
          :doc "|Emit the complete deterministic Cirru source module (defstruct + decode-*-row + encode-*-row) for a list of RecordSpec definitions."
          :code $ quote $ defn gen-record-module-cirru (specs)
            let
                defs $ gen-record-defs specs
                def-blocks $ loop
                    xs defs
                    acc $ empty-str-list
                  match (destruct-list xs)
                    (:none) acc
                    (:some d tail)
                      recur tail $ .append acc $ :cirru d
              join-string def-blocks "|\n\n"
          :schema $ quote $ Fn (List RecordSpec) (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |multi-record-module-and-wire-imports)
            :code $ quote $ do
              let
                  src "|type Task = {\n  id: int\n  owner_username: text\n  detail: Option<text>\n}\n\ntype MetricPoint = {\n  metric_key: text\n  sample_value: float\n  active: bool\n}"
                match (parse-unid-type-defs src)
                  (:err msg) (assert= msg |unexpected)
                  (:ok specs)
                    let
                        defs $ gen-record-defs specs
                        mod-src $ gen-record-module-cirru specs
                        imports-src $ gen-wire-refer-cirru specs
                      assert= (.len defs) 6
                      assert= (gen-wire-refer-cirru specs) "|unionid.wire :refer $ UnidValue row-safe-int unid-int row-text unid-text row-opt-str unid-opt-text row-float unid-float row-bool unid-bool"
                      assert=
                        .includes? mod-src "|defstruct Task (:id Number) (:owner-username String) (:detail (Option String))"
                        , true
                      assert= (.includes? mod-src "|defn decode-metric-point-row (row)") true
                      assert= (.includes? mod-src "|defn encode-metric-point-row (record)") true
                      assert= (.includes? imports-src |row-opt-str) true
                , true
        'gen-wire-refer-cirru $ %{} 'CodeEntry
          :doc "|Generate the minimal Cirru :require import rule ('unionid.wire :refer $ UnidValue ...') needed by generated record codecs."
          :code $ quote $ defn gen-wire-refer-cirru (specs)
            let
                used $ loop
                    xs specs
                    ordered $ [] |UnidValue
                  match (destruct-list xs)
                    (:none) ordered
                    (:some spec tail)
                      let
                          next-ordered $ loop
                              fs $ :fields spec
                              o ordered
                            match (destruct-list fs)
                              (:none) o
                              (:some f ftail)
                                let
                                    dec-fn $ field->row-decoder-fn f
                                    enc-fn $ field->row-encoder-fn f
                                    o1 $ if (.includes? o dec-fn) o $ .append o dec-fn
                                    o2 $ if (.includes? o1 enc-fn) o1 $ .append o1 enc-fn
                                  recur ftail o2
                        recur tail next-ordered
              str "|unionid.wire :refer $ " $ join-string used "| "
          :schema $ quote $ Fn (List RecordSpec) (-> String)
        'parse-one-field-entry $ %{} 'CodeEntry
          :doc "|Parse one 'column_name: type [= default]' entry inside a .unid record declaration into FieldSpec."
          :code $ quote $ defn parse-one-field-entry (struct-name entry)
            match (split-once-char entry |:)
              (:none)
                Result :err $ str "|malformed field declaration '" entry "|' in record '" struct-name "|' (expected 'name: type')"
              (:some pair)
                let
                    col-name $ trim $ :left pair
                    rhs $ trim $ :right pair
                  if
                    not $ valid-column-ident? col-name
                    Result :err $ str "|invalid field name '" col-name "|' in record '" struct-name |'
                    let?
                        ty-text $ strip-field-default rhs
                        parsed $ parse-unid-field-type ty-text
                      Result :ok $ field-spec col-name (:scalar parsed) (:optional? parsed)
          :schema $ quote $ Fn String String
            -> $ Result FieldSpec String
        'parse-query-describe-json $ %{} 'CodeEntry
          :doc "|Decode the versioned JSON contract emitted by 'unionid query describe --schema <schema> --file <query>' into QueryContract."
          :code $ quote $ defn parse-query-describe-json (json-text)
            match (json:parse json-text)
              (:err msg)
                Result :err $ str "|invalid unionid query describe JSON: " msg
              (:ok doc)
                match doc
                  (:object root)
                    let?
                        operation $ require-json-string-field root |operation
                        query-digest $ require-json-string-field root |query_digest
                        canonical-source $ require-json-string-field root |canonical_source
                        params-arr $ require-json-array-field root |parameters
                        params $ decode-query-params-json params-arr
                        res-obj $ require-json-object-field root |result
                        cardinality $ require-json-string-field res-obj |cardinality
                        affected-rows? $ require-json-bool-field res-obj |affected_rows
                        fields-arr $ require-json-array-field res-obj |fields
                        fields $ decode-query-fields-json fields-arr
                      Result :ok $ QueryContract :operation operation :cardinality cardinality :query-digest query-digest :canonical-source canonical-source :affected-rows? affected-rows? :parameters params :fields fields
                  _ $ Result :err "|unionid query describe JSON root must be an object"
          :schema $ quote $ Fn String
            -> $ Result QueryContract String
        'parse-record-fields-block $ %{} 'CodeEntry
          :doc "|Parse the interior of a .unid record '{ ... }' block into a validated RecordSpec."
          :code $ quote $ defn parse-record-fields-block (struct-name body)
            let?
                entries $ split-field-entries body
              if (.empty? entries)
                Result :err $ str "|record '" struct-name "|' must declare at least one field"
                loop
                    xs entries
                    seen-cols $ empty-str-list
                    seen-fields $ empty-str-list
                    acc $ empty-field-specs
                  match (destruct-list xs)
                    (:none)
                      Result :ok $ record-spec struct-name acc
                    (:some entry tail)
                      match (parse-one-field-entry struct-name entry)
                        (:err msg)
                          Result :err $ str "|in record '" struct-name "|': " msg
                        (:ok fs)
                          let
                              col $ :column-name fs
                              fld $ :field-name fs
                            if (.includes? seen-cols col)
                              Result :err $ str "|duplicate column '" col "|' in record '" struct-name |'
                              if (.includes? seen-fields fld)
                                Result :err $ str "|duplicate kebab-case field ':" fld "|' in record '" struct-name |'
                                recur tail (.append seen-cols col) (.append seen-fields fld) (.append acc fs)
          :schema $ quote $ Fn String String
            -> $ Result RecordSpec String
        'parse-scalar-name $ %{} 'CodeEntry
          :doc "|Parse a base .unid scalar type name (int, float, bool, text, bytes and standard aliases) into FieldScalar."
          :code $ quote $ defn parse-scalar-name (raw)
            let
                t $ trim raw
              cond
                  or (= t |int) (= t |i64) (= t |integer)
                  Result :ok $ FieldScalar :int
                (or (= t |float) (= t |f64) (= t |double))
                  Result :ok $ FieldScalar :float
                (or (= t |bool) (= t |boolean))
                  Result :ok $ FieldScalar :bool
                (or (= t |text) (= t |string))
                  Result :ok $ FieldScalar :text
                (= t |bytes)
                  Result :ok $ FieldScalar :bytes
                true $ Result :err $ str "|unsupported .unid scalar type: '" t |'
          :schema $ quote $ Fn String
            -> $ Result FieldScalar String
        'parse-schema-json $ %{} 'CodeEntry
          :doc "|Parse RecordSpec definitions from unionid schema JSON output (supports 'unionid schema describe', 'unionid schema check --format json', and 'introspect: schema' payloads)."
          :code $ quote $ defn parse-schema-json (json-text)
            match (json:parse json-text)
              (:err msg)
                Result :err $ str "|invalid unionid schema JSON: " msg
              (:ok doc)
                match doc
                  (:object root)
                    match (.get root |types)
                      (:some types-val)
                        match types-val
                          (:array types-arr)
                            loop
                                xs types-arr
                                acc $ empty-record-specs
                              match (destruct-list xs)
                                (:none) (Result :ok acc)
                                (:some item tail)
                                  match item
                                    (:object tobj)
                                      match (require-json-string-field tobj |name)
                                        (:err msg) (Result :err msg)
                                        (:ok type-name)
                                          match (require-json-object-field tobj |shape)
                                            (:err msg) (Result :err msg)
                                            (:ok shape-obj)
                                              match (require-json-string-field shape-obj |kind)
                                                (:err msg) (Result :err msg)
                                                (:ok kind)
                                                  if (= kind |record)
                                                    match (require-json-array-field shape-obj |fields)
                                                      (:err msg) (Result :err msg)
                                                      (:ok fields-arr)
                                                        match (decode-describe-record-fields type-name fields-arr)
                                                          (:err msg) (Result :err msg)
                                                          (:ok spec)
                                                            recur tail $ .append acc spec
                                                    recur tail acc
                                    _ $ Result :err "|entry in 'types' array of schema describe JSON must be an object"
                          _ $ Result :err "|'types' field in schema JSON must be an array"
                      (:none)
                        match (.get root |normalized)
                          (:some norm-val)
                            match norm-val
                              (:string norm-src) (parse-unid-type-defs norm-src)
                              _ $ Result :err "|'normalized' field in unionid schema check JSON must be a string"
                          (:none)
                            match (.get root |schema_source)
                              (:some src-val)
                                match src-val
                                  (:string src-text) (parse-unid-type-defs src-text)
                                  _ $ Result :err "|'schema_source' field in introspection JSON must be a string"
                              (:none)
                                Result :err "|unrecognized unionid schema JSON: expected 'types' (schema describe), 'normalized' (schema check), or 'schema_source' (introspection)"
                  _ $ Result :err "|unionid schema JSON root must be an object"
          :schema $ quote $ Fn String
            -> $ Result (List RecordSpec) String
          :tests $ [] $ %{} 'TestEntry (:name |describe-and-check-json-formats)
            :code $ quote $ do
              let
                  unid-src "|type Task = {\n  id: int\n  owner_username: text\n  detail: Option<text>\n  pending: bool\n}\n"
                  describe-json "|{\"version\":4,\"types\":[{\"id\":\"1\",\"name\":\"State\",\"shape\":{\"kind\":\"sum\",\"variants\":[]}},{\"id\":\"2\",\"name\":\"Task\",\"shape\":{\"kind\":\"record\",\"fields\":[{\"id\":\"3\",\"name\":\"id\",\"shape\":{\"kind\":\"int\",\"min\":\"-1\",\"max\":\"1\"},\"input_omittable\":false},{\"id\":\"4\",\"name\":\"owner_username\",\"shape\":{\"kind\":\"text\",\"encoding\":\"utf-8\"},\"input_omittable\":false},{\"id\":\"5\",\"name\":\"detail\",\"shape\":{\"kind\":\"option\",\"item\":{\"kind\":\"text\",\"encoding\":\"utf-8\"}},\"input_omittable\":true},{\"id\":\"6\",\"name\":\"pending\",\"shape\":{\"kind\":\"bool\"},\"input_omittable\":false}]}}],\"tables\":[]}"
                  check-json "|{\"schema\":{\"revision\":1,\"hash\":\"sha256:abc\"},\"normalized\":\"struct Task {\\n  id: int\\n  owner_username: text\\n  detail: Option<text>\\n  pending: bool\\n}\\n\"}"
                assert= (parse-schema-json describe-json) (parse-unid-type-defs unid-src)
                assert= (parse-schema-json check-json) (parse-unid-type-defs unid-src)
                assert=
                  .err? $ parse-schema-json |not-json
                  , true
                assert=
                  .err? $ parse-schema-json "|{\"unexpected\":1}"
                  , true
                , true
        'parse-unid-field-type $ %{} 'CodeEntry
          :doc "|Parse a .unid column type expression (scalar or Option<scalar>) into ParsedFieldType."
          :code $ quote $ defn parse-unid-field-type (raw-type)
            let
                t $ trim raw-type
              if (.empty? t) (Result :err "|field type must not be empty")
                if (.starts-with? t |Option<)
                  if
                    not $ .ends-with? t |>
                    Result :err $ str "|malformed Option field type (missing closing '>'): '" t |'
                    let
                        inner $ trim $ .strip-suffix (.strip-prefix t |Option<) |>
                      if (.empty? inner) (Result :err "|Option<> requires an inner scalar type")
                        match (parse-scalar-name inner)
                          (:ok scalar)
                            Result :ok $ ParsedFieldType :scalar scalar :optional? true
                          (:err _)
                            Result :err $ str "|unsupported or nested Option inner type in '" t |'
                  if (.includes? t |<)
                    Result :err $ str "|unsupported parameterized .unid field type: '" t |'
                    match (parse-scalar-name t)
                      (:ok scalar)
                        Result :ok $ ParsedFieldType :scalar scalar :optional? false
                      (:err msg) (Result :err msg)
          :schema $ quote $ Fn String
            -> $ Result ParsedFieldType String
        'parse-unid-type-defs $ %{} 'CodeEntry
          :doc "|Parse declarative .unid record declarations ('type Name = { ... }' and 'struct Name { ... }') into ordered RecordSpec values, mapping snake_case DB columns to kebab-case Calcit struct fields."
          :code $ quote $ defn parse-unid-type-defs (unid-source)
            let?
                clean-src $ strip-unid-comments unid-source
              loop
                  cur clean-src
                  seen-types $ empty-str-list
                  acc $ empty-record-specs
                let
                    trimmed $ trim cur
                  if (.empty? trimmed) (Result :ok acc)
                    match (take-ident-prefix trimmed)
                      (:none)
                        Result :err $ str "|unexpected token in .unid schema near: " $ .slice trimmed 0 (Some 32)
                      (:some kw-pair)
                        let
                            kw $ :left kw-pair
                            after-kw $ trim $ :right kw-pair
                          cond
                              = kw |type
                              match (take-ident-prefix after-kw)
                                (:none) (Result :err "|expected PascalCase type name after 'type'")
                                (:some name-pair)
                                  let
                                      type-name $ :left name-pair
                                      after-name $ trim $ :right name-pair
                                    if
                                      not $ valid-type-ident? type-name
                                      Result :err $ str "|invalid record type name '" type-name "|' (must start with an uppercase ASCII letter)"
                                      if
                                        not $ .starts-with? after-name |=
                                        Result :err $ str "|expected '=' after 'type " type-name |'
                                        let
                                            after-eq $ trim $ .strip-prefix after-name |=
                                          if (.starts-with? after-eq |{)
                                            if (.includes? seen-types type-name)
                                              Result :err $ str "|duplicate record type '" type-name |'
                                              match (take-brace-block after-eq false)
                                                (:err msg) (Result :err msg)
                                                (:ok blk)
                                                  match
                                                    parse-record-fields-block type-name $ :left blk
                                                    (:err msg) (Result :err msg)
                                                    (:ok spec)
                                                      recur (:right blk) (.append seen-types type-name) (.append acc spec)
                                            if
                                              or (.starts-with? after-eq ||)
                                                match (take-ident-prefix after-eq)
                                                  (:none) false
                                                  (:some vp)
                                                    and
                                                      valid-type-ident? $ :left vp
                                                      .starts-with?
                                                        trim $ :right vp
                                                        , ||
                                              recur (skip-sum-type-body after-eq) seen-types acc
                                              Result :err $ str "|expected '{ ... }' record definition after 'type " type-name "| ='"
                            (= kw |struct)
                              match (take-ident-prefix after-kw)
                                (:none) (Result :err "|expected PascalCase struct name after 'struct'")
                                (:some name-pair)
                                  let
                                      type-name $ :left name-pair
                                      after-name $ trim $ :right name-pair
                                    if
                                      not $ valid-type-ident? type-name
                                      Result :err $ str "|invalid struct name '" type-name "|' (must start with an uppercase ASCII letter)"
                                      if (.includes? seen-types type-name)
                                        Result :err $ str "|duplicate record type '" type-name |'
                                        match (take-brace-block after-name false)
                                          (:err msg) (Result :err msg)
                                          (:ok blk)
                                            match
                                              parse-record-fields-block type-name $ :left blk
                                              (:err msg) (Result :err msg)
                                              (:ok spec)
                                                recur (:right blk) (.append seen-types type-name) (.append acc spec)
                            (or (= kw |enum) (= kw |table) (= kw |create) (= kw |sequence))
                              match (skip-non-record-statement trimmed)
                                (:err msg) (Result :err msg)
                                (:ok rem) (recur rem seen-types acc)
                            true $ Result :err $ str "|unexpected top-level declaration '" kw "|' in .unid schema"
          :schema $ quote $ Fn String
            -> $ Result (List RecordSpec) String
          :tests $ [] $ %{} 'TestEntry (:name |multi-type-unid-source-comments-and-errors)
            :code $ quote $ do
              let
                  schema-src "|# Declarative unionid schema\nsequence task_seq start 1\n\nenum TaskState {\n  Pending\n  Done\n}\n\ntype StatusAlias = Pending | Done\n\ntype Task = {\n  id: int # primary key\n  owner_username: text\n  detail: Option<text>\n  pending: bool\n  effort_score: float\n  parent_id: Option<int>\n  completion_ratio: Option<float>\n  pinned: Option<bool>\n  digest_b64: bytes\n  attachment_blob: Option<bytes>\n  created_at_ms: int\n}\n\nstruct AuditLog {\n  log_id: int, actor_name: text = \"system #default\", extra_note: Option<text>\n}\n\ntable tasks: Task {\n  key id\n}\n\ncreate index tasks (owner_username)\n"
                match (parse-unid-type-defs schema-src)
                  (:err msg) (assert= msg |unexpected-parse-error)
                  (:ok specs)
                    do
                      assert= (.len specs) 2
                      match (.get specs 0)
                        (:none) (assert= true false)
                        (:some task-spec)
                          do
                            assert= (:struct-name task-spec) |Task
                            assert= (:record-prefix task-spec) |task
                            assert=
                              .len $ :fields task-spec
                              , 11
                            assert=
                              .get (:fields task-spec) 1
                              Some $ FieldSpec :column-name |owner_username :field-name |owner-username :scalar (FieldScalar :text) :optional? false
                            assert=
                              .get (:fields task-spec) 2
                              Some $ FieldSpec :column-name |detail :field-name |detail :scalar (FieldScalar :text) :optional? true
                            assert=
                              .get (:fields task-spec) 5
                              Some $ FieldSpec :column-name |parent_id :field-name |parent-id :scalar (FieldScalar :int) :optional? true
                            assert=
                              .get (:fields task-spec) 8
                              Some $ FieldSpec :column-name |digest_b64 :field-name |digest-b64 :scalar (FieldScalar :bytes) :optional? false
                            assert=
                              .get (:fields task-spec) 10
                              Some $ FieldSpec :column-name |created_at_ms :field-name |created-at-ms :scalar (FieldScalar :int) :optional? false
                      match (.get specs 1)
                        (:none) (assert= true false)
                        (:some audit-spec)
                          do
                            assert= (:struct-name audit-spec) |AuditLog
                            assert= (:record-prefix audit-spec) |audit-log
                            assert=
                              .len $ :fields audit-spec
                              , 3
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { id: uuid }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { id: Option<uuid> }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { id: Option<Option<text>> }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { id: Option<> }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { id: Option<text }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { broken_field }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type bad = { id: int }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { 123col: int }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { id: int, id: text }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Task = { id: int }\ntype Task = { id: text }"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|type Bad = { id: int"
                  , true
                assert=
                  .err? $ parse-unid-type-defs "|struct Bad { s: text = \"unterminated }"
                  , true
                , true
        'pascal->kebab $ %{} 'CodeEntry
          :doc "|Convert a PascalCase or CamelCase record name (such as Task, TodoItem, HTTPRequest, UserID) to kebab-case (task, todo-item, http-request, user-id)."
          :code $ quote $ defn pascal->kebab (s)
            let
                raw $ loop
                    xs $ .chars s
                    prev-kind |start
                    acc |
                  match (destruct-list xs)
                    (:none) acc
                    (:some ch tail)
                      if
                        or (= ch |_) (= ch |-)
                        if
                          or (= prev-kind |start) (= prev-kind |sep)
                          recur tail prev-kind acc
                          recur tail |sep $ str acc |-
                        if (ascii-upper? ch)
                          let
                              low $ ascii-char-lower ch
                              next-lower? $ match (destruct-list tail)
                                (:none) false
                                (:some nxt _) (ascii-lower? nxt)
                              need-sep? $ or (= prev-kind |lower)
                                and (= prev-kind |upper) next-lower?
                            recur tail |upper $ if need-sep? (str acc |- low) (str acc low)
                          recur tail |lower $ str acc ch
              if (.ends-with? raw |-) (.strip-suffix raw |-) raw
          :schema $ quote $ Fn String (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |snake-and-pascal-case-mapping)
            :code $ quote $ do
              assert= (snake->kebab |id) |id
              assert= (snake->kebab |owner_username) |owner-username
              assert= (snake->kebab |created_at_ms) |created-at-ms
              assert= (pascal->kebab |Task) |task
              assert= (pascal->kebab |TaskRecord) |task-record
              assert= (pascal->kebab |TodoItem) |todo-item
              assert= (pascal->kebab |HTTPRequest) |http-request
              assert= (pascal->kebab |UserID) |user-id
              assert= (pascal->kebab |OAuth2Token) |o-auth2-token
              assert= (pascal->kebab |AuditLogV2) |audit-log-v2
              , true
        'record-spec $ %{} 'CodeEntry
          :doc "|Construct a RecordSpec from a PascalCase struct name and FieldSpec list, deriving :record-prefix via pascal->kebab."
          :code $ quote $ defn record-spec (struct-name fields)
            RecordSpec :struct-name struct-name :record-prefix (pascal->kebab struct-name) :fields fields
          :schema $ quote $ Fn String (List FieldSpec) (-> RecordSpec)
        'record-spec-with-prefix $ %{} 'CodeEntry
          :doc "|Construct a RecordSpec with an explicit custom :record-prefix for decode-<prefix>-row and encode-<prefix>-row."
          :code $ quote $ defn record-spec-with-prefix (struct-name record-prefix fields) (RecordSpec :struct-name struct-name :record-prefix record-prefix :fields fields)
          :schema $ quote $ Fn String String (List FieldSpec) (-> RecordSpec)
        'scalar->calcit-type $ %{} 'CodeEntry
          :doc "|Map a FieldScalar to its Static-Core Calcit nominal type name (Number, Bool, or String)."
          :code $ quote $ defn scalar->calcit-type (scalar)
            match scalar
              (:int) |Number
              (:float) |Number
              (:bool) |Bool
              (:text) |String
              (:bytes) |String
          :schema $ quote $ Fn FieldScalar (-> String)
        'skip-non-record-statement $ %{} 'CodeEntry
          :doc "|Advance past a non-record .unid schema statement (table, enum, create index/reference, sequence)."
          :code $ quote $ defn skip-non-record-statement (s)
            match (split-once-char s "|\n")
              (:none)
                if (.includes? s |{)
                  match (split-once-char s |{)
                    (:none) (Result :ok |)
                    (:some p)
                      let?
                          blk $ take-brace-block
                            str |{ $ :right p
                            , true
                        Result :ok $ :right blk
                  Result :ok |
              (:some line-pair)
                let
                    first-line $ :left line-pair
                  if (.includes? first-line |{)
                    match (split-once-char s |{)
                      (:none)
                        Result :ok $ :right line-pair
                      (:some p)
                        let?
                            blk $ take-brace-block
                              str |{ $ :right p
                              , true
                          Result :ok $ :right blk
                    Result :ok $ :right line-pair
          :schema $ quote $ Fn String
            -> $ Result String String
        'skip-sum-type-body $ %{} 'CodeEntry
          :doc "|Skip variant lines of a 'type Name = | Variant ...' sum type until the next top-level .unid declaration."
          :code $ quote $ defn skip-sum-type-body (s)
            loop
                cur s
              let
                  trimmed $ trim cur
                if (.empty? trimmed) | $ match (take-ident-prefix trimmed)
                  (:some p)
                    let
                        kw $ :left p
                        after-kw $ :right p
                      if
                        and (top-level-keyword? kw)
                          match
                            destruct-list $ .chars after-kw
                            (:none) false
                            (:some c _) (ascii-whitespace? c)
                        , trimmed $ match (split-once-char trimmed "|\n")
                          (:none) |
                          (:some lp)
                            recur $ :right lp
                  (:none)
                    match (split-once-char trimmed "|\n")
                      (:none) |
                      (:some lp)
                        recur $ :right lp
          :schema $ quote $ Fn String (-> String)
        'snake->kebab $ %{} 'CodeEntry
          :doc "|Convert a snake_case column identifier (such as owner_username or created_at_ms) to kebab-case (owner-username, created-at-ms)."
          :code $ quote $ defn snake->kebab (s) (.replace s |_ |-)
          :schema $ quote $ Fn String (-> String)
        'split-field-entries $ %{} 'CodeEntry
          :doc "|Split a record '{ ... }' interior into individual field declarations at top-level commas and newlines."
          :code $ quote $ defn split-field-entries (body)
            loop
                xs $ .chars body
                angle-depth 0
                paren-depth 0
                in-quote? false
                escaped? false
                cur |
                acc $ empty-str-list
              match (destruct-list xs)
                (:none)
                  if
                    not $ and (= angle-depth 0) (= paren-depth 0) (not in-quote?)
                    Result :err "|unbalanced '<...>' or '(...)' in .unid record field block"
                    let
                        trimmed $ trim cur
                      Result :ok $ if (.empty? trimmed) acc $ .append acc trimmed
                (:some ch tail)
                  if in-quote?
                    if escaped?
                      recur tail angle-depth paren-depth true false (str cur ch) acc
                      if (= ch |\)
                        recur tail angle-depth paren-depth true true (str cur ch) acc
                        if (= ch "|\"")
                          recur tail angle-depth paren-depth false false (str cur ch) acc
                          recur tail angle-depth paren-depth true false (str cur ch) acc
                    if (= ch "|\"")
                      recur tail angle-depth paren-depth true false (str cur ch) acc
                      if (= ch |<)
                        recur tail (+ angle-depth 1) paren-depth false false (str cur ch) acc
                        if (= ch |>)
                          if (> angle-depth 0)
                            recur tail (- angle-depth 1) paren-depth false false (str cur ch) acc
                            Result :err "|unexpected '>' in .unid record field declaration"
                          if
                            or (= ch "|(") (= ch |[)
                            recur tail angle-depth (+ paren-depth 1) false false (str cur ch) acc
                            if
                              or (= ch "|)") (= ch |])
                              if (> paren-depth 0)
                                recur tail angle-depth (- paren-depth 1) false false (str cur ch) acc
                                Result :err "|unexpected closing bracket in .unid record field declaration"
                              if
                                and (= angle-depth 0) (= paren-depth 0)
                                  or (= ch |,) (= ch "|\n")
                                let
                                    trimmed $ trim cur
                                  recur tail 0 0 false false | $ if (.empty? trimmed) acc $ .append acc trimmed
                                recur tail angle-depth paren-depth false false (str cur ch) acc
          :schema $ quote $ Fn String
            -> $ Result (List String) String
        'split-once-char $ %{} 'CodeEntry
          :doc "|Split s at the first occurrence of sep into Option<StrPair>."
          :code $ quote $ defn split-once-char (s sep)
            match (.find-index s sep)
              (:none) None
              (:some idx)
                Some $ StrPair :left
                  .slice s 0 $ Some idx
                  , :right $ .slice s
                    + idx $ .len sep
                    , None
          :schema $ quote $ Fn String String
            -> $ Option StrPair
        'strip-field-default $ %{} 'CodeEntry
          :doc "|Strip an optional '= <default>' suffix from a .unid field type expression."
          :code $ quote $ defn strip-field-default (type-and-default)
            loop
                xs $ .chars type-and-default
                angle-depth 0
                idx 0
              match (destruct-list xs)
                (:none)
                  Result :ok $ trim type-and-default
                (:some ch tail)
                  if (= ch |<)
                    recur tail (+ angle-depth 1) (+ idx 1)
                    if (= ch |>)
                      recur tail
                        if (> angle-depth 0) (- angle-depth 1) 0
                        + idx 1
                      if
                        and (= angle-depth 0) (= ch |=)
                        let
                            ty-part $ trim $ .slice type-and-default 0 (Some idx)
                            def-part $ trim $ .slice type-and-default (+ idx 1) None
                          if (.empty? def-part)
                            Result :err "|missing default value expression after '=' in field declaration"
                            Result :ok ty-part
                        recur tail angle-depth $ + idx 1
          :schema $ quote $ Fn String
            -> $ Result String String
        'strip-unid-comments $ %{} 'CodeEntry
          :doc "|Strip all # comments across a multi-line .unid document."
          :code $ quote $ defn strip-unid-comments (source)
            loop
                lines $ .split-lines source
                line-no 1
                acc $ empty-str-list
              match (destruct-list lines)
                (:none)
                  Result :ok $ join-string acc "|\n"
                (:some ln tail)
                  match (strip-unid-line-comment ln)
                    (:ok clean)
                      recur tail (+ line-no 1) (.append acc clean)
                    (:err msg)
                      Result :err $ str "|line " (.to-string line-no) "|: " msg
          :schema $ quote $ Fn String
            -> $ Result String String
        'strip-unid-line-comment $ %{} 'CodeEntry
          :doc "|Strip trailing # comments from a single .unid source line while preserving # inside double-quoted string literals."
          :code $ quote $ defn strip-unid-line-comment (line)
            loop
                xs $ .chars line
                in-quote? false
                escaped? false
                acc |
              match (destruct-list xs)
                (:none)
                  if in-quote? (Result :err "|unterminated string literal in .unid source") (Result :ok acc)
                (:some ch tail)
                  if in-quote?
                    if escaped?
                      recur tail true false $ str acc ch
                      if (= ch |\)
                        recur tail true true $ str acc ch
                        if (= ch "|\"")
                          recur tail false false $ str acc ch
                          recur tail true false $ str acc ch
                    if (= ch |#) (Result :ok acc)
                      if (= ch "|\"")
                        recur tail true false $ str acc ch
                        recur tail false false $ str acc ch
          :schema $ quote $ Fn String
            -> $ Result String String
        'take-brace-block $ %{} 'CodeEntry
          :doc "|Extract the interior of a balanced '{ ... }' block and return StrPair(:left interior, :right remainder)."
          :code $ quote $ defn take-brace-block (s allow-nested?)
            if
              not $ .starts-with? s |{
              Result :err "|expected '{' to open block"
              let
                  after-open $ .strip-prefix s |{
                loop
                    xs $ .chars after-open
                    depth 1
                    in-quote? false
                    escaped? false
                    consumed 0
                    acc |
                  match (destruct-list xs)
                    (:none) (Result :err "|unclosed '{' block in .unid schema")
                    (:some ch tail)
                      if in-quote?
                        if escaped?
                          recur tail depth true false (+ consumed 1) (str acc ch)
                          if (= ch |\)
                            recur tail depth true true (+ consumed 1) (str acc ch)
                            if (= ch "|\"")
                              recur tail depth false false (+ consumed 1) (str acc ch)
                              recur tail depth true false (+ consumed 1) (str acc ch)
                        if (= ch "|\"")
                          recur tail depth true false (+ consumed 1) (str acc ch)
                          if (= ch |{)
                            if (not allow-nested?)
                              Result :err "|nested '{' record blocks are not supported in flat record specifications"
                              recur tail (+ depth 1) false false (+ consumed 1) (str acc ch)
                            if (= ch |})
                              if (= depth 1)
                                Result :ok $ StrPair :left acc :right $ .slice after-open (+ consumed 1) None
                                recur tail (- depth 1) false false (+ consumed 1) (str acc ch)
                              recur tail depth false false (+ consumed 1) (str acc ch)
          :schema $ quote $ Fn String Bool
            -> $ Result StrPair String
        'take-ident-prefix $ %{} 'CodeEntry
          :doc "|Consume a leading [A-Za-z0-9_]+ token from s, returning StrPair(:left token, :right remainder)."
          :code $ quote $ defn take-ident-prefix (s)
            loop
                xs $ .chars s
                ident |
                consumed 0
              match (destruct-list xs)
                (:none)
                  if (.empty? ident) None $ Some $ StrPair :left ident :right |
                (:some ch tail)
                  if (ascii-ident-char? ch)
                    recur tail (str ident ch) (+ consumed 1)
                    if (.empty? ident) None $ Some $ StrPair :left ident :right (.slice s consumed None)
          :schema $ quote $ Fn String
            -> $ Option StrPair
        'top-level-keyword? $ %{} 'CodeEntry
          :doc "|Return true when kw begins a top-level .unid schema declaration."
          :code $ quote $ defn top-level-keyword? (kw)
            or (= kw |type) (= kw |struct) (= kw |enum) (= kw |table) (= kw |create) (= kw |sequence)
          :schema $ quote $ Fn String (-> Bool)
        'valid-column-ident? $ %{} 'CodeEntry
          :doc "|Return true when s is a valid .unid field/column identifier [A-Za-z_][A-Za-z0-9_]*."
          :code $ quote $ defn valid-column-ident? (s)
            match
              destruct-list $ .chars s
              (:none) false
              (:some ch0 tail)
                if
                  not $ or (ascii-upper? ch0) (ascii-lower? ch0) (= ch0 |_)
                  , false $ loop
                      xs tail
                    match (destruct-list xs)
                      (:none) true
                      (:some ch rest-xs)
                        if (ascii-ident-char? ch) (recur rest-xs) false
          :schema $ quote $ Fn String (-> Bool)
        'valid-type-ident? $ %{} 'CodeEntry
          :doc "|Return true when s is a valid .unid nominal type identifier starting with an ASCII uppercase letter."
          :code $ quote $ defn valid-type-ident? (s)
            match
              destruct-list $ .chars s
              (:none) false
              (:some ch0 tail)
                if
                  not $ ascii-upper? ch0
                  , false $ loop
                      xs tail
                    match (destruct-list xs)
                      (:none) true
                      (:some ch rest-xs)
                        if (ascii-ident-char? ch) (recur rest-xs) false
          :schema $ quote $ Fn String (-> Bool)
        'validate-query-contract $ %{} 'CodeEntry
          :doc "|Verify that a static QueryContract projects all required columns of RecordSpec with matching scalar types and compatible optionality."
          :code $ quote $ defn validate-query-contract (contract spec)
            loop
                xs $ :fields spec
              match (destruct-list xs)
                (:none) (Result :ok true)
                (:some f tail)
                  let
                      col $ :column-name f
                    match
                      find-query-field (:fields contract) col
                      (:none)
                        if (:optional? f) (recur tail)
                          Result :err $ str "|query contract missing required column '" col "|' for struct " $ :struct-name spec
                      (:some qf)
                        if
                          not $ = (:scalar qf) (:scalar f)
                          Result :err $ str "|query contract type mismatch on column '" col "|' for struct " $ :struct-name spec
                          if
                            and
                              not $ :optional? f
                              :optional? qf
                            Result :err $ str "|query contract column '" col "|' is Option, but struct " (:struct-name spec) "| requires a non-optional value"
                            recur tail
          :schema $ quote $ Fn QueryContract RecordSpec
            -> $ Result Bool String
          :tests $ [] $ %{} 'TestEntry (:name |query-describe-and-response-columns-validation)
            :code $ quote $ do
              let
                  task-spec $ record-spec |Task $ []
                    field-spec |id (FieldScalar :int) false
                    field-spec |owner_username (FieldScalar :text) false
                    field-spec |detail (FieldScalar :text) true
                  q-json "|{\"version\":2,\"schema\":{\"revision\":\"1\",\"hash\":\"sha256:abc\"},\"query_digest\":\"sha256:def\",\"operation\":\"read\",\"canonical_source\":\"from tasks\\nselect {id, owner_username, detail}\\n\",\"parameters\":[{\"name\":\"id\",\"shape\":{\"kind\":\"int\",\"min\":\"-1\",\"max\":\"1\"}}],\"result\":{\"cardinality\":\"at_most_one\",\"affected_rows\":false,\"fields\":[{\"name\":\"id\",\"shape\":{\"kind\":\"int\",\"min\":\"-1\",\"max\":\"1\"}},{\"name\":\"owner_username\",\"shape\":{\"kind\":\"text\",\"encoding\":\"utf-8\"}},{\"name\":\"detail\",\"shape\":{\"kind\":\"option\",\"item\":{\"kind\":\"text\",\"encoding\":\"utf-8\"}}}]}}"
                  missing-req-spec $ record-spec |BadTask $ []
                    field-spec |id (FieldScalar :int) false
                    field-spec |missing_col (FieldScalar :bool) false
                  type-mismatch-spec $ record-spec |WrongTypeTask $ []
                    field-spec |id (FieldScalar :text) false
                  opt-mismatch-spec $ record-spec |NonOptDetailTask $ []
                    field-spec |id (FieldScalar :int) false
                    field-spec |owner_username (FieldScalar :text) false
                    field-spec |detail (FieldScalar :text) false
                  good-cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |owner_username :ty |text) (ColumnMeta :name |detail :ty "|option text")
                  omitted-opt-cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |owner_username :ty |text)
                  bad-cols $ [] (ColumnMeta :name |id :ty |text) (ColumnMeta :name |owner_username :ty |text)
                match (parse-query-describe-json q-json)
                  (:err msg) (assert= msg |unexpected)
                  (:ok contract)
                    do
                      assert= (:operation contract) |read
                      assert= (:cardinality contract) |at_most_one
                      assert=
                        .len $ :parameters contract
                        , 1
                      assert= (validate-query-contract contract task-spec) (Result :ok true)
                      assert=
                        .err? $ validate-query-contract contract missing-req-spec
                        , true
                      assert=
                        .err? $ validate-query-contract contract type-mismatch-spec
                        , true
                      assert=
                        .err? $ validate-query-contract contract opt-mismatch-spec
                        , true
                assert= (validate-response-columns task-spec good-cols) (Result :ok true)
                assert= (validate-response-columns task-spec omitted-opt-cols) (Result :ok true)
                assert=
                  .err? $ validate-response-columns task-spec bad-cols
                  , true
                assert=
                  .err? $ validate-response-columns missing-req-spec good-cols
                  , true
                , true
        'validate-response-columns $ %{} 'CodeEntry
          :doc "|Validate a runtime or mock UnidResponse :columns list against a RecordSpec before decoding rows."
          :code $ quote $ defn validate-response-columns (spec columns)
            loop
                xs $ :fields spec
              match (destruct-list xs)
                (:none) (Result :ok true)
                (:some f tail)
                  let
                      col $ :column-name f
                    match (find-column-meta columns col)
                      (:none)
                        if (:optional? f) (recur tail)
                          Result :err $ str "|response columns missing required column '" col "|' for struct " $ :struct-name spec
                      (:some cm)
                        let
                            raw-ty $ if
                              .starts-with? (:ty cm) "|option "
                              str |Option<
                                trim $ .strip-prefix (:ty cm) "|option "
                                , |>
                              :ty cm
                          match (parse-unid-field-type raw-ty)
                            (:err msg)
                              Result :err $ str "|incompatible response column '" col "|' type '" (:ty cm) "|': " msg
                            (:ok parsed)
                              if
                                not $ = (:scalar parsed) (:scalar f)
                                Result :err $ str "|response column '" col "|' scalar mismatch for struct " $ :struct-name spec
                                if
                                  and
                                    not $ :optional? f
                                    :optional? parsed
                                  Result :err $ str "|response column '" col "|' is optional, but struct " (:struct-name spec) "| requires non-optional"
                                  recur tail
          :schema $ quote $ Fn RecordSpec (List ColumnMeta)
            -> $ Result Bool String
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.codegen $ :require
          unionid.wire :refer $ require-json-array-field require-json-bool-field require-json-object-field require-json-string-field
          unionid.protocol :refer $ ColumnMeta
    'unionid.http-smoke $ %{} 'FileEntry
      :defs $ {}
        'empty-http-headers $ %{} 'CodeEntry
          :doc "|Return a statically typed empty List of core HttpHeader."
          :code $ quote $ defn empty-http-headers () ([])
          :schema $ quote $ Fn
            -> $ List HttpHeader
        'handle-smoke $ %{} 'CodeEntry
          :doc "|WASI HTTP incoming-handler smoke entry validating unionid.wasi outbound execute and health composition."
          :code $ quote $ defn handle-smoke (req)
            let
                cfg $ default-client-config
                backend $ wasi-backend cfg
                headers $ empty-http-headers
              match (:path req)
                |/health $ match (health cfg)
                  (:ok st)
                    Result :ok $ HttpResponse :status 200 :headers headers :body $ HttpBody :text
                      if (:read-only st) |read-only |ready
                  (:err err)
                    Result :ok $ HttpResponse :status 502 :headers headers :body $ HttpBody :text (:code err)
                |/backend-health $ match (health-backend backend)
                  (:ok st)
                    Result :ok $ HttpResponse :status 200 :headers headers :body $ HttpBody :text
                      if (:read-only st) |read-only |ready
                  (:err err)
                    Result :ok $ HttpResponse :status 502 :headers headers :body $ HttpBody :text (:code err)
                |/query $ let
                    q $ with-param (query-request |smoke-1 "|from tasks\nfilter id == $id\nselect {id}") |id $ unid-int-str |9007199254740993
                  match (execute cfg q)
                    (:ok resp)
                      Result :ok $ HttpResponse :status 200 :headers headers :body $ HttpBody :text (:message resp)
                    (:err err)
                      Result :ok $ HttpResponse :status 502 :headers headers :body $ HttpBody :text (:code err)
                |/backend-single $ let
                    q $ with-param (query-request |smoke-2 "|from tasks\nfilter id == $id\nselect {id}") |id $ unid-int-str |9007199254740993
                  match (execute-backend backend q)
                    (:ok resp)
                      match (expect-single-row resp)
                        (:ok _)
                          Result :ok $ HttpResponse :status 200 :headers headers :body $ HttpBody :text |found
                        (:err err)
                          Result :ok $ HttpResponse :status 404 :headers headers :body $ HttpBody :text (:code err)
                    (:err err)
                      Result :ok $ HttpResponse :status 502 :headers headers :body $ HttpBody :text (:code err)
                |/backend-pages $ let
                    q $ with-page (query-request |smoke-3 "|from tasks\nsort id") (page-forward 50)
                    max-pg $ assert-type 10 UInt32
                  match (collect-pages backend q max-pg)
                    (:ok rows)
                      Result :ok $ HttpResponse :status 200 :headers headers :body $ HttpBody :text
                        .to-string $ .len rows
                    (:err err)
                      Result :ok $ HttpResponse :status 502 :headers headers :body $ HttpBody :text (:code err)
                _ $ Result :ok $ HttpResponse :status 404 :headers headers :body (HttpBody :text |not-found)
          :schema $ quote $ Fn HttpRequest
            -> $ Result HttpResponse String
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.http-smoke $ :require
          unionid.wire :refer $ unid-int-str
          unionid.protocol :refer $ expect-single-row page-forward query-request with-page with-param
          unionid.wasi :refer $ default-client-config execute health
          unionid.client :refer $ collect-pages execute-backend health-backend wasi-backend
    'unionid.main $ %{} 'FileEntry
      :defs $ {}
        'main! $ %{} 'CodeEntry
          :doc "|Default pure Static-Core entry verifying wire and protocol namespaces without ambient I/O."
          :code $ quote $ defn main! ()
            let
                cols $ [] $ ColumnMeta :name |id :ty |int
                rows $ [] $ {}
                  |id $ unid-int-str |9007199254740993
                store $ with-mock-rows (empty-mock-store) "|from tasks" cols rows
                backend $ mock-backend store
                req $ with-param (query-request |init-check "|from tasks\nfilter id == $id") |id $ unid-int-str |9007199254740993
                _ $ encode-request req
                _ $ match (execute-backend backend req)
                  (:ok resp) (expect-single-row resp)
                  (:err err) (Result :err err)
              , &unit
          :schema $ quote $ Fn (-> Unit)
        'reload! $ %{} 'CodeEntry (:doc "|No-op reload hook for default library entry.")
          :code $ quote $ defn reload! () &unit
          :schema $ quote $ Fn (-> Unit)
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.main $ :require
          unionid.wire :refer $ UnidValue row-int-str unid-int-str unid-text
          unionid.protocol :refer $ ColumnMeta encode-request expect-single-row query-request with-param
          unionid.mock :refer $ empty-mock-store with-mock-rows
          unionid.wasi :refer $ default-client-config
          unionid.client :refer $ execute-backend mock-backend
          unionid.codegen :refer $ parse-unid-type-defs gen-record-module-cirru
    'unionid.mock $ %{} 'FileEntry
      :defs $ {}
        'UnidMockRule $ %{} 'CodeEntry
          :doc "|In-memory query matching rule mapping an exact or substring query pattern to a mocked Result<UnidResponse, UnidError>."
          :code $ quote $ defstruct UnidMockRule (:match-query String)
            :response $ Result unionid.protocol/UnidResponse unionid.protocol/UnidError
          :schema $ quote StructDef
        'UnidMockStore $ %{} 'CodeEntry
          :doc "|Pure Static-Core in-memory mock store for deterministic multi-backend unit testing without a live unionid server."
          :code $ quote $ defstruct UnidMockStore
            :rules $ List unionid.mock/UnidMockRule
            :cursor-rules $ Map String $ Result unionid.protocol/UnidResponse unionid.protocol/UnidError
            :default-response $ Option $ Result unionid.protocol/UnidResponse unionid.protocol/UnidError
            :replayed-keys $ Set String
            :healthy Bool
            :read-only Bool
          :schema $ quote StructDef
        'empty-cursor-rules $ %{} 'CodeEntry
          :doc "|Return a statically typed empty Map of cursor tokens to mocked responses."
          :code $ quote $ defn empty-cursor-rules () ({})
          :schema $ quote $ Fn
            -> $ Map String $ Result UnidResponse UnidError
        'empty-mock-rules $ %{} 'CodeEntry
          :doc "|Return a statically typed empty List of UnidMockRule."
          :code $ quote $ defn empty-mock-rules () ([])
          :schema $ quote $ Fn
            -> $ List UnidMockRule
        'empty-mock-store $ %{} 'CodeEntry
          :doc "|Construct an empty healthy writable UnidMockStore with no registered rules."
          :code $ quote $ defn empty-mock-store ()
            UnidMockStore :rules (empty-mock-rules) :cursor-rules (empty-cursor-rules) :default-response None :replayed-keys (empty-string-set) :healthy true :read-only false
          :schema $ quote $ Fn (-> UnidMockStore)
        'empty-string-set $ %{} 'CodeEntry (:doc "|Return a statically typed empty Set of String.")
          :code $ quote $ defn empty-string-set () (#{})
          :schema $ quote $ Fn
            -> $ Set String
        'find-exact-rule $ %{} 'CodeEntry
          :doc "|Find the first rule whose :match-query equals query exactly."
          :code $ quote $ defn find-exact-rule (rules query)
            loop
                xs rules
              match (destruct-list xs)
                (:none) None
                (:some item tail)
                  if
                    = (:match-query item) query
                    Some $ :response item
                    recur tail
          :schema $ quote $ Fn (List UnidMockRule) String
            -> $ Option $ Result UnidResponse UnidError
        'find-substring-rule $ %{} 'CodeEntry
          :doc "|Find the first rule whose :match-query is a substring of query."
          :code $ quote $ defn find-substring-rule (rules query)
            loop
                xs rules
              match (destruct-list xs)
                (:none) None
                (:some item tail)
                  if
                    .includes? query $ :match-query item
                    Some $ :response item
                    recur tail
          :schema $ quote $ Fn (List UnidMockRule) String
            -> $ Option $ Result UnidResponse UnidError
        'mock-execute $ %{} 'CodeEntry
          :doc "|Execute a UnidRequest against an in-memory UnidMockStore, echoing request_id and simulating idempotency receipts."
          :code $ quote $ defn mock-execute (store req)
            let
                cursor-match $ match (:page req)
                  (:none) None
                  (:some pg)
                    match (:cursor pg)
                      (:none) None
                      (:some cur)
                        .get (:cursor-rules store) cur
                matched $ match cursor-match
                  (:some res) (Some res)
                  (:none)
                    match
                      find-exact-rule (:rules store) (:query req)
                      (:some res) (Some res)
                      (:none)
                        match
                          find-substring-rule (:rules store) (:query req)
                          (:some res) (Some res)
                          (:none) (:default-response store)
              match matched
                (:none)
                  Result :err $ unid-error |E_MOCK_UNMATCHED $ str "|no mock rule matched unionid query: " (:query req)
                (:some res)
                  match res
                    (:err err) (Result :err err)
                    (:ok resp)
                      Result :ok $ stamp-mock-response store req resp
          :schema $ quote $ Fn UnidMockStore UnidRequest
            -> $ Result UnidResponse UnidError
          :tests $ [] $ %{} 'TestEntry (:name |rules-request-id-echo-and-idempotency)
            :code $ quote $ do
              let
                  cols $ [] (ColumnMeta :name |id :ty |int) (ColumnMeta :name |title :ty |text)
                  todo-row $ {}
                    |id $ unid-int-str |9007199254740993
                    |title $ unid-text "|write unit tests"
                  fallback-resp $ mock-response (empty-column-list) (empty-row-list)
                  store0 $ -> (empty-mock-store)
                    with-mock-rows "|from todos" cols $ [] todo-row
                    with-mock-error "|delete todos" $ unid-error |E_FORBIDDEN "|deletes disabled"
                    with-mock-replayed-key |idem-replayed-1
                  store-with-fallback $ with-mock-default-response store0 $ Result :ok fallback-resp
                  select-req $ query-request |req-select-99 "|from todos\nfilter id == 9007199254740993\nselect {id, title}"
                  delete-req $ query-request |req-del-1 "|delete todos\nfilter id == 1"
                  unmatched-req $ query-request |req-unknown "|from unknown_table"
                  fresh-write $ with-idempotency-key (query-request |req-w1 "|from todos") |idem-fresh-1
                  replayed-write $ with-idempotency-key (query-request |req-w2 "|from todos") |idem-replayed-1
                match (mock-execute store0 select-req)
                  (:err e)
                    assert= (:code e) |unexpected
                  (:ok resp)
                    do
                      assert= (:request-id resp) |req-select-99
                      match (expect-single-row resp)
                        (:err e)
                          assert= (:code e) |unexpected
                        (:ok row)
                          do
                            assert= (row-int-str row |id) (Result :ok |9007199254740993)
                            assert= (row-text row |title) (Result :ok "|write unit tests")
                assert= (mock-execute store0 delete-req)
                  Result :err $ unid-error |E_FORBIDDEN "|deletes disabled"
                match (mock-execute store0 unmatched-req)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |E_MOCK_UNMATCHED
                match (mock-execute store-with-fallback unmatched-req)
                  (:err e)
                    assert= (:code e) |unexpected
                  (:ok resp)
                    do
                      assert= (:request-id resp) |req-unknown
                      assert= (first-row resp) None
                match (mock-execute store0 fresh-write)
                  (:err e)
                    assert= (:code e) |unexpected
                  (:ok resp)
                    assert= (replayed-write? resp) false
                match (mock-execute store0 replayed-write)
                  (:err e)
                    assert= (:code e) |unexpected
                  (:ok resp)
                    assert= (replayed-write? resp) true
                , true
        'mock-health $ %{} 'CodeEntry
          :doc "|Return simulated HealthStatus from a UnidMockStore, or E_UNAVAILABLE when marked unhealthy."
          :code $ quote $ defn mock-health (store)
            if (:healthy store)
              Result :ok $ HealthStatus :version 1 :ok true :read-only $ :read-only store
              Result :err $ unid-error |E_UNAVAILABLE "|mock unionid store is marked unhealthy"
          :schema $ quote $ Fn UnidMockStore
            -> $ Result HealthStatus UnidError
          :tests $ [] $ %{} 'TestEntry (:name |healthy-readonly-and-unhealthy)
            :code $ quote $ do
              let
                  s0 $ empty-mock-store
                  s-ro $ with-mock-read-only s0 true
                  s-down $ with-mock-healthy s0 false
                assert= (mock-health s0)
                  Result :ok $ HealthStatus :version 1 :ok true :read-only false
                assert= (mock-health s-ro)
                  Result :ok $ HealthStatus :version 1 :ok true :read-only true
                match (mock-health s-down)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |E_UNAVAILABLE
                , true
        'mock-response $ %{} 'CodeEntry
          :doc "|Build a baseline protocol v1 UnidResponse from column descriptors and wire rows."
          :code $ quote $ defn mock-response (columns rows)
            UnidResponse :version 1 :request-id |mock :message
              str
                .to-string $ .len rows
                , "| row(s)"
              , :columns columns :rows rows :affected-rows None :upsert-action None :page None :idempotency None :schema None
          :schema $ quote $ Fn (List ColumnMeta)
            List $ Map String UnidValue
            -> UnidResponse
        'stamp-mock-response $ %{} 'CodeEntry
          :doc "|Echo :request-id from UnidRequest onto UnidResponse and populate simulated IdempotencyInfo when :idempotency-key is present."
          :code $ quote $ defn stamp-mock-response (store req resp)
            let
                next-idem $ match (:idempotency-key req)
                  (:none) (:idempotency resp)
                  (:some key)
                    if
                      .includes? (:replayed-keys store) key
                      match (:idempotency resp)
                        (:some info)
                          Some $ IdempotencyInfo :key key :digest (:digest info) :replayed true :committed-sequence (:committed-sequence info) :durability $ :durability info
                        (:none)
                          Some $ IdempotencyInfo :key key :digest |sha256:mock :replayed true :committed-sequence |1 :durability |durable
                      match (:idempotency resp)
                        (:some info) (Some info)
                        (:none)
                          Some $ IdempotencyInfo :key key :digest |sha256:mock :replayed false :committed-sequence |1 :durability |durable
              UnidResponse :version (:version resp) :request-id (:request-id req) :message (:message resp) :columns (:columns resp) :rows (:rows resp) :affected-rows (:affected-rows resp) :upsert-action (:upsert-action resp) :page (:page resp) :idempotency next-idem :schema $ :schema resp
          :schema $ quote $ Fn UnidMockStore UnidRequest UnidResponse (-> UnidResponse)
        'upsert-mock-rule $ %{} 'CodeEntry
          :doc "|Replace an existing UnidMockRule with the same :match-query or append next-rule in registration order."
          :code $ quote $ defn upsert-mock-rule (rules next-rule)
            loop
                xs rules
                replaced false
                acc $ empty-mock-rules
              match (destruct-list xs)
                (:none)
                  if replaced acc $ .append acc next-rule
                (:some item tail)
                  if
                    = (:match-query item) (:match-query next-rule)
                    recur tail true $ .append acc next-rule
                    recur tail replaced $ .append acc item
          :schema $ quote $ Fn (List UnidMockRule) UnidMockRule
            -> $ List UnidMockRule
        'with-mock-cursor-error $ %{} 'CodeEntry
          :doc "|Register a cursor-specific UnidError for testing mid-stream pagination failures."
          :code $ quote $ defn with-mock-cursor-error (store cursor err)
            let
                next-cursors $ .merge (:cursor-rules store)
                  {} $ cursor $ Result :err err
              UnidMockStore :rules (:rules store) :cursor-rules next-cursors :default-response (:default-response store) :replayed-keys (:replayed-keys store) :healthy (:healthy store) :read-only $ :read-only store
          :schema $ quote $ Fn UnidMockStore String UnidError (-> UnidMockStore)
        'with-mock-cursor-response $ %{} 'CodeEntry
          :doc "|Register a cursor-specific UnidResponse for multi-page keyset pagination tests."
          :code $ quote $ defn with-mock-cursor-response (store cursor resp)
            let
                next-cursors $ .merge (:cursor-rules store)
                  {} $ cursor $ Result :ok resp
              UnidMockStore :rules (:rules store) :cursor-rules next-cursors :default-response (:default-response store) :replayed-keys (:replayed-keys store) :healthy (:healthy store) :read-only $ :read-only store
          :schema $ quote $ Fn UnidMockStore String UnidResponse (-> UnidMockStore)
        'with-mock-default-response $ %{} 'CodeEntry
          :doc "|Configure an optional fallback Result<UnidResponse, UnidError> when no query rule matches."
          :code $ quote $ defn with-mock-default-response (store fallback)
            UnidMockStore :rules (:rules store) :cursor-rules (:cursor-rules store) :default-response (Some fallback) :replayed-keys (:replayed-keys store) :healthy (:healthy store) :read-only $ :read-only store
          :schema $ quote $ Fn UnidMockStore (Result UnidResponse UnidError) (-> UnidMockStore)
        'with-mock-error $ %{} 'CodeEntry
          :doc "|Register a mocked UnidError failure for queries matching match-query."
          :code $ quote $ defn with-mock-error (store match-query err)
            let
                rule $ UnidMockRule :match-query match-query :response $ Result :err err
                next-rules $ upsert-mock-rule (:rules store) rule
              UnidMockStore :rules next-rules :cursor-rules (:cursor-rules store) :default-response (:default-response store) :replayed-keys (:replayed-keys store) :healthy (:healthy store) :read-only $ :read-only store
          :schema $ quote $ Fn UnidMockStore String UnidError (-> UnidMockStore)
        'with-mock-healthy $ %{} 'CodeEntry
          :doc "|Set whether mock-health reports healthy readiness or an E_UNAVAILABLE error."
          :code $ quote $ defn with-mock-healthy (store healthy)
            UnidMockStore :rules (:rules store) :cursor-rules (:cursor-rules store) :default-response (:default-response store) :replayed-keys (:replayed-keys store) :healthy healthy :read-only $ :read-only store
          :schema $ quote $ Fn UnidMockStore Bool (-> UnidMockStore)
        'with-mock-read-only $ %{} 'CodeEntry
          :doc "|Set the :read-only flag returned by mock-health when healthy."
          :code $ quote $ defn with-mock-read-only (store read-only)
            UnidMockStore :rules (:rules store) :cursor-rules (:cursor-rules store) :default-response (:default-response store) :replayed-keys (:replayed-keys store) :healthy (:healthy store) :read-only read-only
          :schema $ quote $ Fn UnidMockStore Bool (-> UnidMockStore)
        'with-mock-replayed-key $ %{} 'CodeEntry
          :doc "|Mark an idempotency_key as already committed so mock-execute simulates an idempotent replay (:replayed true)."
          :code $ quote $ defn with-mock-replayed-key (store key)
            let
                next-keys $ .include (:replayed-keys store) key
              UnidMockStore :rules (:rules store) :cursor-rules (:cursor-rules store) :default-response (:default-response store) :replayed-keys next-keys :healthy (:healthy store) :read-only $ :read-only store
          :schema $ quote $ Fn UnidMockStore String (-> UnidMockStore)
        'with-mock-response $ %{} 'CodeEntry
          :doc "|Register a mocked successful UnidResponse for queries matching match-query."
          :code $ quote $ defn with-mock-response (store match-query resp)
            let
                rule $ UnidMockRule :match-query match-query :response $ Result :ok resp
                next-rules $ upsert-mock-rule (:rules store) rule
              UnidMockStore :rules next-rules :cursor-rules (:cursor-rules store) :default-response (:default-response store) :replayed-keys (:replayed-keys store) :healthy (:healthy store) :read-only $ :read-only store
          :schema $ quote $ Fn UnidMockStore String UnidResponse (-> UnidMockStore)
        'with-mock-rows $ %{} 'CodeEntry
          :doc "|Register mocked columns and wire rows as a successful UnidResponse for queries matching match-query."
          :code $ quote $ defn with-mock-rows (store match-query columns rows)
            with-mock-response store match-query $ mock-response columns rows
          :schema $ quote $ Fn UnidMockStore String (List ColumnMeta)
            List $ Map String UnidValue
            -> UnidMockStore
        'with-response-idempotency $ %{} 'CodeEntry
          :doc "|Attach IdempotencyInfo receipt metadata onto a mocked UnidResponse."
          :code $ quote $ defn with-response-idempotency (resp idem)
            UnidResponse :version (:version resp) :request-id (:request-id resp) :message (:message resp) :columns (:columns resp) :rows (:rows resp) :affected-rows (:affected-rows resp) :upsert-action (:upsert-action resp) :page (:page resp) :idempotency (Some idem) :schema $ :schema resp
          :schema $ quote $ Fn UnidResponse IdempotencyInfo (-> UnidResponse)
        'with-response-page $ %{} 'CodeEntry
          :doc "|Attach PageInfo continuation metadata onto a mocked UnidResponse."
          :code $ quote $ defn with-response-page (resp page)
            UnidResponse :version (:version resp) :request-id (:request-id resp) :message (:message resp) :columns (:columns resp) :rows (:rows resp) :affected-rows (:affected-rows resp) :upsert-action (:upsert-action resp) :page (Some page) :idempotency (:idempotency resp) :schema $ :schema resp
          :schema $ quote $ Fn UnidResponse PageInfo (-> UnidResponse)
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.mock $ :require
          unionid.wire :refer $ UnidValue unid-int-str unid-text row-int-str row-text
          unionid.protocol :refer $ ColumnMeta HealthStatus IdempotencyInfo PageDirection PageInfo SchemaIdentity UnidError UnidRequest UnidResponse empty-column-list empty-row-list expect-single-row first-row page-forward query-request replayed-write? unid-error with-idempotency-key with-page
    'unionid.protocol $ %{} 'FileEntry
      :defs $ {}
        'ColumnMeta $ %{} 'CodeEntry
          :doc "|Ordered column name and unionid schema type descriptor in a query or returning response."
          :code $ quote $ defstruct ColumnMeta (:name String) (:ty String)
          :schema $ quote StructDef
        'HealthStatus $ %{} 'CodeEntry
          :doc "|Value-free readiness status returned by GET /v1/health."
          :code $ quote $ defstruct HealthStatus (:version Number) (:ok Bool) (:read-only Bool)
          :schema $ quote StructDef
        'IdempotencyInfo $ %{} 'CodeEntry
          :doc "|Mutation idempotency receipt metadata distinguishing first commit from deterministic replay."
          :code $ quote $ defstruct IdempotencyInfo (:key String) (:digest String) (:replayed Bool) (:committed-sequence String) (:durability String)
          :schema $ quote StructDef
        'PageDirection $ %{} 'CodeEntry
          :doc "|Keyset pagination traversal direction (:forward or :backward)."
          :code $ quote $ defenum PageDirection (:forward) (:backward)
          :schema $ quote EnumDef
        'PageInfo $ %{} 'CodeEntry
          :doc "|Pagination continuation metadata returned by unionid for a bounded page query."
          :code $ quote $ defstruct PageInfo (:limit Number) (:direction unionid.protocol/PageDirection) (:snapshot-sequence String)
            :next-cursor $ Option String
            :previous-cursor $ Option String
            :has-more Bool
          :schema $ quote StructDef
        'PageSpec $ %{} 'CodeEntry
          :doc "|Structured keyset pagination request parameters (limit 1..=1000, direction, and optional opaque cursor token)."
          :code $ quote $ defstruct PageSpec (:limit Number) (:direction unionid.protocol/PageDirection)
            :cursor $ Option String
          :schema $ quote StructDef
        'SchemaIdentity $ %{} 'CodeEntry
          :doc "|Database catalog schema revision and content hash precondition/metadata."
          :code $ quote $ defstruct SchemaIdentity (:revision Number) (:hash String)
          :schema $ quote StructDef
        'UnidError $ %{} 'CodeEntry
          :doc "|Structured unionid protocol, query, constraint, authentication, or transport error."
          :code $ quote $ defstruct UnidError (:code String) (:message String)
            :constraint $ Option String
            :hint $ Option String
          :schema $ quote StructDef
        'UnidRequest $ %{} 'CodeEntry
          :doc "|Transport-neutral unionid protocol v1 request envelope for POST /v1/query."
          :code $ quote $ defstruct UnidRequest (:version Number) (:request-id String) (:query String)
            :params $ Map String unionid.wire/UnidValue
            :idempotency-key $ Option String
            :page $ Option unionid.protocol/PageSpec
            :schema $ Option unionid.protocol/SchemaIdentity
            :introspect $ Option String
          :schema $ quote StructDef
        'UnidResponse $ %{} 'CodeEntry
          :doc "|Decoded successful unionid protocol v1 response envelope with lossless typed rows and continuation metadata."
          :code $ quote $ defstruct UnidResponse (:version Number) (:request-id String) (:message String)
            :columns $ List unionid.protocol/ColumnMeta
            :rows $ List $ Map String unionid.wire/UnidValue
            :affected-rows $ Option Number
            :upsert-action $ Option String
            :page $ Option unionid.protocol/PageInfo
            :idempotency $ Option unionid.protocol/IdempotencyInfo
            :schema $ Option unionid.protocol/SchemaIdentity
          :schema $ quote StructDef
        'collect-pages-with $ %{} 'CodeEntry
          :doc "|Execute a paginated query page by page using next-page-spec, accumulating rows up to max-pages and failing with UnidError :code 'pagination_limit_exceeded' if has-more remains true."
          :code $ quote $ defn collect-pages-with (req max-pages exec-fn)
            if (= max-pages 0)
              Result :err $ unid-error |pagination_limit_exceeded "|collect-pages-with requires max-pages >= 1"
              loop
                  current-req req
                  pages-fetched 0
                  acc $ empty-row-list
                match (exec-fn current-req)
                  (:err err) (Result :err err)
                  (:ok resp)
                    let
                        merged $ .concat acc $ :rows resp
                        next-count $ + pages-fetched 1
                      match (:page resp)
                        (:none) (Result :ok merged)
                        (:some pg)
                          if
                            not $ :has-more pg
                            Result :ok merged
                            if (>= next-count max-pages)
                              Result :err $ unid-error |pagination_limit_exceeded $ str "|pagination exceeded max-pages limit (" (.to-string max-pages) "|) while has_more is still true"
                              match (next-page-spec pg)
                                (:some next-spec)
                                  recur (with-page current-req next-spec) next-count merged
                                (:none)
                                  Result :err $ unid-error |E_PROTOCOL_PAGINATION "|unionid response reported has_more=true without next_cursor"
          :schema $ quote $ Fn UnidRequest UInt32
            Fn UnidRequest $ -> $ Result UnidResponse UnidError
            -> $ Result
              List $ Map String UnidValue
              , UnidError
          :tests $ [] $ %{} 'TestEntry (:name |bounded-cursor-pagination-and-limit-guard)
            :code $ quote $ do
              let
                  cols $ [] $ ColumnMeta :name |id :ty |int
                  r1 $ {} $ |id (UnidValue :int-str |1)
                  r2 $ {} $ |id (UnidValue :int-str |2)
                  r3 $ {} $ |id (UnidValue :int-str |3)
                  r4 $ {} $ |id (UnidValue :int-str |4)
                  r5 $ {} $ |id (UnidValue :int-str |5)
                  pg1 $ Some $ PageInfo :limit 2 :direction (PageDirection :forward) :snapshot-sequence |99 :next-cursor (Some |cur-1) :previous-cursor None :has-more true
                  pg2 $ Some $ PageInfo :limit 2 :direction (PageDirection :forward) :snapshot-sequence |99 :next-cursor (Some |cur-2) :previous-cursor (Some |cur-0) :has-more true
                  pg3 $ Some $ PageInfo :limit 2 :direction (PageDirection :forward) :snapshot-sequence |99 :next-cursor None :previous-cursor (Some |cur-1) :has-more false
                  pg-broken $ Some $ PageInfo :limit 2 :direction (PageDirection :forward) :snapshot-sequence |99 :next-cursor None :previous-cursor None :has-more true
                  paged-exec $ fn (req)
                    fn-type $ Fn UnidRequest $ -> (Result UnidResponse UnidError)
                    let
                        cursor-opt $ match (:page req)
                          (:none) None
                          (:some sp) (:cursor sp)
                      match cursor-opt
                        (:none)
                          Result :ok $ UnidResponse :version 1 :request-id (:request-id req) :message |p1 :columns cols :rows ([] r1 r2) :affected-rows None :upsert-action None :page pg1 :idempotency None :schema None
                        (:some cur)
                          if (= cur |cur-1)
                            Result :ok $ UnidResponse :version 1 :request-id (:request-id req) :message |p2 :columns cols :rows ([] r3 r4) :affected-rows None :upsert-action None :page pg2 :idempotency None :schema None
                            if (= cur |cur-2)
                              Result :ok $ UnidResponse :version 1 :request-id (:request-id req) :message |p3 :columns cols :rows ([] r5) :affected-rows None :upsert-action None :page pg3 :idempotency None :schema None
                              Result :err $ unid-error |E_CURSOR "|unexpected cursor"
                  broken-cursor-exec $ fn (req)
                    fn-type $ Fn UnidRequest $ -> (Result UnidResponse UnidError)
                    Result :ok $ UnidResponse :version 1 :request-id (:request-id req) :message |broken :columns cols :rows ([] r1) :affected-rows None :upsert-action None :page pg-broken :idempotency None :schema None
                  base-req $ with-page (query-request |list-items "|from items\nsort id") (page-forward 2)
                assert=
                  collect-pages-with base-req (assert-type 3 UInt32) paged-exec
                  Result :ok $ [] r1 r2 r3 r4 r5
                match
                  collect-pages-with base-req (assert-type 2 UInt32) paged-exec
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |pagination_limit_exceeded
                match
                  collect-pages-with base-req (assert-type 0 UInt32) paged-exec
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |pagination_limit_exceeded
                match
                  collect-pages-with base-req (assert-type 3 UInt32) broken-cursor-exec
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |E_PROTOCOL_PAGINATION
                , true
        'count-query-source $ %{} 'CodeEntry
          :doc "|Build a valid Unionid row-count query using 'aggregate { row_count = count }' (no argument after count) with an optional filter expression."
          :code $ quote $ defn count-query-source (table filter-expr)
            let
                base $ str "|from " table
                agg "|aggregate { row_count = count }"
              match filter-expr
                (:none) (str base "|\n" agg)
                (:some raw)
                  let
                      trimmed $ .trim raw
                    if (.empty? trimmed) (str base "|\n" agg)
                      let
                          clause $ if (.starts-with? trimmed "|filter ") trimmed $ str "|filter " trimmed
                        str base "|\n" clause "|\n" agg
          :schema $ quote $ Fn String (Option String) (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |valid-unionid-count-syntax)
            :code $ quote $ do
              assert= (count-query-source |tasks None) "|from tasks\naggregate { row_count = count }"
              assert=
                count-query-source |tasks $ Some "|   "
                , "|from tasks\naggregate { row_count = count }"
              assert=
                count-query-source |tasks $ Some "|status == $status"
                , "|from tasks\nfilter status == $status\naggregate { row_count = count }"
              assert=
                count-query-source |tasks $ Some "|filter owner == $uid"
                , "|from tasks\nfilter owner == $uid\naggregate { row_count = count }"
              assert=
                .includes? (count-query-source |tasks None) "|count id"
                , false
              , true
        'decode-column-meta $ %{} 'CodeEntry
          :doc "|Decode one column metadata object ({name, ty}) into ColumnMeta."
          :code $ quote $ defn decode-column-meta (raw)
            match raw
              (:object obj)
                match (require-json-string-field obj |name)
                  (:err msg) (Result :err msg)
                  (:ok name)
                    match (require-json-string-field obj |ty)
                      (:err msg) (Result :err msg)
                      (:ok ty)
                        Result :ok $ ColumnMeta :name name :ty ty
              _ $ Result :err "|column metadata entry must be a JSON object"
          :schema $ quote $ Fn JsonValue
            -> $ Result ColumnMeta String
        'decode-columns-list $ %{} 'CodeEntry
          :doc "|Decode a JSON array of column descriptors into List<ColumnMeta>."
          :code $ quote $ defn decode-columns-list (items)
            loop
                xs items
                acc $ empty-column-list
              match (destruct-list xs)
                (:none) (Result :ok acc)
                (:some item tail)
                  match (decode-column-meta item)
                    (:err msg) (Result :err msg)
                    (:ok col)
                      recur tail $ .append acc col
          :schema $ quote $ Fn (List JsonValue)
            -> $ Result (List ColumnMeta) String
        'decode-count-response $ %{} 'CodeEntry
          :doc "|Decode the 'row_count' integer from a Unionid count query response, defaulting to 0 on empty rows or null count."
          :code $ quote $ defn decode-count-response (resp)
            match (first-row resp)
              (:none) (Result :ok 0)
              (:some row)
                match (.get row |row_count)
                  (:none)
                    Result :err $ unid-error |invalid_response "|missing row column 'row_count'"
                  (:some _)
                    match (row-opt-int row |row_count)
                      (:ok opt)
                        match opt
                          (:none) (Result :ok 0)
                          (:some n) (Result :ok n)
                      (:err msg)
                        Result :err $ unid-error |invalid_response msg
          :schema $ quote $ Fn UnidResponse
            -> $ Result Number UnidError
          :tests $ [] $ %{} 'TestEntry (:name |count-response-decoding)
            :code $ quote $ do
              let
                  empty-resp $ UnidResponse :version 1 :request-id |cnt-1 :message |ok :columns (empty-column-list) :rows (empty-row-list) :affected-rows None :upsert-action None :page None :idempotency None :schema None
                  ok-resp $ UnidResponse :version 1 :request-id |cnt-1 :message |ok :columns (empty-column-list) :rows
                    [] $ {} $ |row_count (unid-int-str |42)
                    , :affected-rows None :upsert-action None :page None :idempotency None :schema None
                  null-resp $ UnidResponse :version 1 :request-id |cnt-1 :message |ok :columns (empty-column-list) :rows
                    [] $ {} $ |row_count (unid-null)
                    , :affected-rows None :upsert-action None :page None :idempotency None :schema None
                  none-resp $ UnidResponse :version 1 :request-id |cnt-1 :message |ok :columns (empty-column-list) :rows
                    [] $ {} $ |row_count (unid-none)
                    , :affected-rows None :upsert-action None :page None :idempotency None :schema None
                  bad-type-resp $ UnidResponse :version 1 :request-id |cnt-1 :message |ok :columns (empty-column-list) :rows
                    [] $ {} $ |row_count (unid-text |oops)
                    , :affected-rows None :upsert-action None :page None :idempotency None :schema None
                  missing-col-resp $ UnidResponse :version 1 :request-id |cnt-1 :message |ok :columns (empty-column-list) :rows
                    [] $ {} $ |other (unid-int-str |1)
                    , :affected-rows None :upsert-action None :page None :idempotency None :schema None
                assert= (decode-count-response empty-resp) (Result :ok 0)
                assert= (decode-count-response ok-resp) (Result :ok 42)
                assert= (decode-count-response null-resp) (Result :ok 0)
                assert= (decode-count-response none-resp) (Result :ok 0)
                match (decode-count-response bad-type-resp)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |invalid_response
                match (decode-count-response missing-col-resp)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |invalid_response
                , true
        'decode-error-object $ %{} 'CodeEntry
          :doc "|Decode a unionid error JSON object ({code, message, constraint?, hint?}) into UnidError."
          :code $ quote $ defn decode-error-object (obj)
            match (require-json-string-field obj |code)
              (:err msg) (Result :err msg)
              (:ok code)
                match (require-json-string-field obj |message)
                  (:err msg) (Result :err msg)
                  (:ok message)
                    match (opt-json-string-field obj |constraint)
                      (:err msg) (Result :err msg)
                      (:ok constraint)
                        match (opt-json-string-field obj |hint)
                          (:err msg) (Result :err msg)
                          (:ok hint)
                            Result :ok $ UnidError :code code :message message :constraint constraint :hint hint
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result UnidError String
        'decode-failed-envelope $ %{} 'CodeEntry
          :doc "|Extract a structured UnidError from a response object where ok is false."
          :code $ quote $ defn decode-failed-envelope (obj)
            match (.get obj |error)
              (:some err-raw)
                match err-raw
                  (:object err-obj)
                    match (decode-error-object err-obj)
                      (:ok unid-err) unid-err
                      (:err msg)
                        unid-error |E_PROTOCOL_DECODE $ str "|malformed error object in response: " msg
                  _ $ unid-error |E_PROTOCOL_DECODE "|field 'error' in failed response must be a JSON object"
              (:none)
                match (.get obj |message)
                  (:some msg-raw)
                    match msg-raw
                      (:string msg) (unid-error |E_QUERY msg)
                      _ $ unid-error |E_PROTOCOL "|protocol response reported ok=false without error object"
                  (:none)
                    unid-error |E_PROTOCOL "|protocol response reported ok=false without error object"
          :schema $ quote $ Fn (Map String JsonValue) (-> UnidError)
        'decode-health $ %{} 'CodeEntry
          :doc "|Decode a GET /v1/health JSON payload into Result<HealthStatus, UnidError>."
          :code $ quote $ defn decode-health (raw-text)
            match (json:parse raw-text)
              (:err parse-msg)
                Result :err $ unid-error |E_PROTOCOL_DECODE $ str "|invalid JSON in unionid health response: " parse-msg
              (:ok doc)
                match doc
                  (:object obj)
                    match (require-json-bool-field obj |ok)
                      (:err msg)
                        Result :err $ unid-error |E_PROTOCOL_DECODE msg
                      (:ok ok-flag)
                        if
                          and (not ok-flag) (.contains-key? obj |error)
                          Result :err $ decode-failed-envelope obj
                          match (require-json-number-field obj |version)
                            (:err msg)
                              Result :err $ unid-error |E_PROTOCOL_DECODE msg
                            (:ok version)
                              if
                                not $ = version 1
                                Result :err $ unid-error |E_PROTOCOL_VERSION $ str "|unsupported unionid health response version: " (.to-string version)
                                match (require-json-bool-field obj |read_only)
                                  (:err msg)
                                    Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                  (:ok read-only)
                                    Result :ok $ HealthStatus :version version :ok ok-flag :read-only read-only
                  _ $ Result :err $ unid-error |E_PROTOCOL_DECODE "|unionid health response must be a JSON object"
          :schema $ quote $ Fn String
            -> $ Result HealthStatus UnidError
          :tests $ [] $ %{} 'TestEntry (:name |decode-health-and-auth-error)
            :code $ quote $ do
              assert= (decode-health "|{\"version\":1,\"ok\":true,\"read_only\":false}")
                Result :ok $ HealthStatus :version 1 :ok true :read-only false
              assert= (decode-health "|{\"version\":1,\"ok\":true,\"read_only\":true}")
                Result :ok $ HealthStatus :version 1 :ok true :read-only true
              assert=
                decode-health "|{\"version\":1,\"ok\":false,\"error\":{\"code\":\"E_UNAUTHORIZED\",\"message\":\"missing or invalid bearer token\"}}"
                Result :err $ unid-error |E_UNAUTHORIZED "|missing or invalid bearer token"
              assert=
                .err? $ decode-health |not-json
                , true
              , true
        'decode-idempotency-object $ %{} 'CodeEntry
          :doc "|Decode an idempotency receipt JSON object into IdempotencyInfo."
          :code $ quote $ defn decode-idempotency-object (obj)
            match (require-json-string-field obj |key)
              (:err msg) (Result :err msg)
              (:ok key)
                match (require-json-string-field obj |digest)
                  (:err msg) (Result :err msg)
                  (:ok digest)
                    match (require-json-bool-field obj |replayed)
                      (:err msg) (Result :err msg)
                      (:ok replayed)
                        match (require-json-string-field obj |committed_sequence)
                          (:err msg) (Result :err msg)
                          (:ok committed-seq)
                            match (require-json-string-field obj |durability)
                              (:err msg) (Result :err msg)
                              (:ok durability)
                                Result :ok $ IdempotencyInfo :key key :digest digest :replayed replayed :committed-sequence committed-seq :durability durability
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result IdempotencyInfo String
        'decode-opt-idempotency $ %{} 'CodeEntry
          :doc "|Decode optional top-level 'idempotency' metadata from a response object."
          :code $ quote $ defn decode-opt-idempotency (obj)
            match (.get obj |idempotency)
              (:none) (Result :ok None)
              (:some raw)
                match raw
                  (:null) (Result :ok None)
                  (:object idem-obj)
                    .map (decode-idempotency-object idem-obj)
                      fn (i) (Some i)
                  _ $ Result :err "|field 'idempotency' must be a JSON object or null"
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result (Option IdempotencyInfo) String
        'decode-opt-page-info $ %{} 'CodeEntry
          :doc "|Decode optional top-level 'page' metadata from a response object."
          :code $ quote $ defn decode-opt-page-info (obj)
            match (.get obj |page)
              (:none) (Result :ok None)
              (:some raw)
                match raw
                  (:null) (Result :ok None)
                  (:object pg-obj)
                    .map (decode-page-info-object pg-obj)
                      fn (p) (Some p)
                  _ $ Result :err "|field 'page' must be a JSON object or null"
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result (Option PageInfo) String
        'decode-opt-schema $ %{} 'CodeEntry
          :doc "|Decode optional top-level 'schema' metadata from a response object."
          :code $ quote $ defn decode-opt-schema (obj)
            match (.get obj |schema)
              (:none) (Result :ok None)
              (:some raw)
                match raw
                  (:null) (Result :ok None)
                  (:object sch-obj)
                    .map (decode-schema-object sch-obj)
                      fn (s) (Some s)
                  _ $ Result :err "|field 'schema' must be a JSON object or null"
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result (Option SchemaIdentity) String
        'decode-page-info-object $ %{} 'CodeEntry
          :doc "|Decode a page metadata JSON object into PageInfo."
          :code $ quote $ defn decode-page-info-object (obj)
            match (require-json-number-field obj |limit)
              (:err msg) (Result :err msg)
              (:ok limit)
                let
                    dir-res $ match (.get obj |direction)
                      (:none)
                        Result :ok $ PageDirection :forward
                      (:some dir-json)
                        match dir-json
                          (:string s) (str->page-direction s)
                          _ $ Result :err "|page.direction must be a JSON string"
                  match dir-res
                    (:err msg) (Result :err msg)
                    (:ok direction)
                      match (require-json-string-field obj |snapshot_sequence)
                        (:err msg) (Result :err msg)
                        (:ok snap-seq)
                          match (opt-json-string-field obj |next_cursor)
                            (:err msg) (Result :err msg)
                            (:ok next-cur)
                              match (opt-json-string-field obj |previous_cursor)
                                (:err msg) (Result :err msg)
                                (:ok prev-cur)
                                  match (require-json-bool-field obj |has_more)
                                    (:err msg) (Result :err msg)
                                    (:ok has-more)
                                      Result :ok $ PageInfo :limit limit :direction direction :snapshot-sequence snap-seq :next-cursor next-cur :previous-cursor prev-cur :has-more has-more
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result PageInfo String
        'decode-response $ %{} 'CodeEntry
          :doc "|Decode a unionid protocol v1 JSON response string into Result<UnidResponse, UnidError>."
          :code $ quote $ defn decode-response (raw-text)
            match (json:parse raw-text)
              (:err parse-msg)
                Result :err $ unid-error |E_PROTOCOL_DECODE $ str "|invalid JSON in unionid response: " parse-msg
              (:ok doc)
                match doc
                  (:object obj)
                    match (require-json-bool-field obj |ok)
                      (:err msg)
                        Result :err $ unid-error |E_PROTOCOL_DECODE msg
                      (:ok ok-flag)
                        if (not ok-flag)
                          Result :err $ decode-failed-envelope obj
                          match (require-json-number-field obj |version)
                            (:err msg)
                              Result :err $ unid-error |E_PROTOCOL_DECODE msg
                            (:ok version)
                              if
                                not $ = version 1
                                Result :err $ unid-error |E_PROTOCOL_VERSION $ str "|unsupported unionid protocol response version: " (.to-string version)
                                match (require-json-string-field obj |request_id)
                                  (:err msg)
                                    Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                  (:ok request-id)
                                    match (require-json-string-field obj |message)
                                      (:err msg)
                                        Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                      (:ok message)
                                        match (require-json-array-field obj |columns)
                                          (:err msg)
                                            Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                          (:ok cols-json)
                                            match (decode-columns-list cols-json)
                                              (:err msg)
                                                Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                              (:ok columns)
                                                match (require-json-array-field obj |rows)
                                                  (:err msg)
                                                    Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                                  (:ok rows-json)
                                                    match (decode-rows-list rows-json)
                                                      (:err msg)
                                                        Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                                      (:ok rows)
                                                        match (opt-json-number-field obj |affected_rows)
                                                          (:err msg)
                                                            Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                                          (:ok affected-rows)
                                                            match (opt-json-string-field obj |upsert_action)
                                                              (:err msg)
                                                                Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                                              (:ok upsert-action)
                                                                match (decode-opt-page-info obj)
                                                                  (:err msg)
                                                                    Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                                                  (:ok page-info)
                                                                    match (decode-opt-idempotency obj)
                                                                      (:err msg)
                                                                        Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                                                      (:ok idem-info)
                                                                        match (decode-opt-schema obj)
                                                                          (:err msg)
                                                                            Result :err $ unid-error |E_PROTOCOL_DECODE msg
                                                                          (:ok schema-info)
                                                                            Result :ok $ UnidResponse :version version :request-id request-id :message message :columns columns :rows rows :affected-rows affected-rows :upsert-action upsert-action :page page-info :idempotency idem-info :schema schema-info
                  _ $ Result :err $ unid-error |E_PROTOCOL_DECODE "|unionid response must be a JSON object"
          :schema $ quote $ Fn String
            -> $ Result UnidResponse UnidError
          :tests $ [] $ %{} 'TestEntry (:name |decode-ok-page-idempotency-and-errors)
            :code $ quote $ do
              let
                  page-payload "|{\"version\":1,\"request_id\":\"task-42\",\"ok\":true,\"message\":\"1 row(s)\",\"columns\":[{\"name\":\"id\",\"ty\":\"int\"},{\"name\":\"status\",\"ty\":\"Status\"}],\"rows\":[{\"id\":{\"type\":\"int\",\"value\":\"9007199254740993\"},\"status\":{\"type\":\"named\",\"type_id\":\"9\",\"value\":{\"type\":\"variant\",\"name\":\"Pending\",\"variant_id\":\"16\",\"args\":[]}}}],\"schema\":{\"revision\":2,\"hash\":\"sha256:def\"},\"page\":{\"limit\":100,\"direction\":\"forward\",\"snapshot_sequence\":\"42\",\"next_cursor\":\"u1.next.mac\",\"previous_cursor\":null,\"has_more\":true}}"
                  idem-payload "|{\"version\":1,\"request_id\":\"attempt-2\",\"ok\":true,\"message\":\"1 row affected\",\"columns\":[],\"rows\":[],\"affected_rows\":1,\"upsert_action\":\"inserted\",\"idempotency\":{\"key\":\"create-task-42\",\"digest\":\"sha256:111\",\"replayed\":true,\"committed_sequence\":\"17\",\"durability\":\"durable\"}}"
                  err-payload "|{\"version\":1,\"request_id\":\"attempt-3\",\"ok\":false,\"message\":\"duplicate key\",\"columns\":[],\"rows\":[],\"error\":{\"code\":\"E_CONSTRAINT\",\"message\":\"duplicate primary key\",\"constraint\":\"primary_key\",\"hint\":\"use upsert\"}}"
                  auth-payload "|{\"version\":1,\"ok\":false,\"error\":{\"code\":\"E_UNAUTHORIZED\",\"message\":\"missing or invalid bearer token\"}}"
                match (decode-response page-payload)
                  (:err e)
                    assert= (:code e) |unexpected
                  (:ok resp)
                    do
                      assert= (:request-id resp) |task-42
                      assert=
                        .len $ :columns resp
                        , 2
                      assert=
                        .len $ :rows resp
                        , 1
                      assert= (:schema resp)
                        Some $ SchemaIdentity :revision 2 :hash |sha256:def
                      match (:page resp)
                        (:none) (assert= true false)
                        (:some pg)
                          do
                            assert= (:snapshot-sequence pg) |42
                            assert= (:has-more pg) true
                            assert= (next-page-spec pg)
                              Some $ page-after 100 |u1.next.mac
                            assert= (previous-page-spec pg) None
                match (decode-response idem-payload)
                  (:err e)
                    assert= (:code e) |unexpected
                  (:ok resp)
                    do
                      assert= (:affected-rows resp) (Some 1)
                      assert= (:upsert-action resp) (Some |inserted)
                      assert= (:idempotency resp)
                        Some $ IdempotencyInfo :key |create-task-42 :digest |sha256:111 :replayed true :committed-sequence |17 :durability |durable
                assert= (decode-response err-payload)
                  Result :err $ unid-error-full |E_CONSTRAINT "|duplicate primary key" (Some |primary_key) (Some "|use upsert")
                assert= (decode-response auth-payload)
                  Result :err $ unid-error |E_UNAUTHORIZED "|missing or invalid bearer token"
                , true
        'decode-rows-list $ %{} 'CodeEntry
          :doc "|Decode a JSON array of wire row objects into List<Map<String, UnidValue>>."
          :code $ quote $ defn decode-rows-list (items)
            loop
                xs items
                acc $ empty-row-list
              match (destruct-list xs)
                (:none) (Result :ok acc)
                (:some item tail)
                  match item
                    (:object row-obj)
                      match (json-map->unid-map row-obj)
                        (:err msg) (Result :err msg)
                        (:ok row-map)
                          recur tail $ .append acc row-map
                    _ $ Result :err "|response row entry must be a JSON object"
          :schema $ quote $ Fn (List JsonValue)
            -> $ Result
              List $ Map String UnidValue
              , String
        'decode-schema-object $ %{} 'CodeEntry
          :doc "|Decode a schema identity JSON object ({revision, hash}) into SchemaIdentity."
          :code $ quote $ defn decode-schema-object (obj)
            match (require-json-number-field obj |revision)
              (:err msg) (Result :err msg)
              (:ok rev)
                match (require-json-string-field obj |hash)
                  (:err msg) (Result :err msg)
                  (:ok hash)
                    Result :ok $ SchemaIdentity :revision rev :hash hash
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result SchemaIdentity String
        'empty-column-list $ %{} 'CodeEntry
          :doc "|Return a statically typed empty List of ColumnMeta."
          :code $ quote $ defn empty-column-list () ([])
          :schema $ quote $ Fn
            -> $ List ColumnMeta
        'empty-row-list $ %{} 'CodeEntry
          :doc "|Return a statically typed empty List of decoded wire rows."
          :code $ quote $ defn empty-row-list () ([])
          :schema $ quote $ Fn
            -> $ List $ Map String UnidValue
        'encode-request $ %{} 'CodeEntry
          :doc "|Serialize a UnidRequest into a compact single-line RFC 8259 JSON payload for POST /v1/query."
          :code $ quote $ defn encode-request (req)
            json:stringify $ request->json req
          :schema $ quote $ Fn UnidRequest (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |encode-mutation-page-and-introspect)
            :code $ quote $ do
              let
                  row-val $ UnidValue :record $ {}
                    |id $ UnidValue :int-str |9007199254740993
                    |status $ UnidValue :variant |Inbox |0 $ []
                  mut-req $ -> (query-request |todo-42 "|insert todos $row\nreturning") (with-param |row row-val) (with-idempotency-key |create-todo-42)
                    with-schema $ SchemaIdentity :revision 2 :hash |sha256:abc
                  mut-parsed $ json:parse $ encode-request mut-req
                  pg-req $ with-page (query-request |todos-1 "|from todos\nsort id") (page-forward 100)
                  pg-json $ request->json pg-req
                  intro-req $ introspect-request |inspect-1 |types
                  intro-json $ request->json intro-req
                assert= mut-parsed $ Result :ok $ request->json mut-req
                match pg-json
                  (:object obj)
                    do
                      assert= (.contains-key? obj |idempotency_key) false
                      assert= (.get obj |page)
                        Some $ JsonValue :object $ {}
                          |limit $ JsonValue :number 100
                          |direction $ JsonValue :string |forward
                  _ $ assert= true false
                match intro-json
                  (:object obj)
                    do
                      assert= (.get obj |query)
                        Some $ JsonValue :string |
                      assert= (.get obj |introspect)
                        Some $ JsonValue :string |types
                  _ $ assert= true false
                , true
        'expect-single-row $ %{} 'CodeEntry
          :doc "|Extract the unique row from a UnidResponse, returning UnidError :code 'not_found' when 0 rows and 'multiple_rows' when more than 1 row."
          :code $ quote $ defn expect-single-row (resp)
            let
                rows $ :rows resp
                n $ .len rows
              if (= n 0)
                Result :err $ unid-error |not_found "|expected exactly 1 row in unionid response, got 0"
                if (> n 1)
                  Result :err $ unid-error |multiple_rows $ str "|expected exactly 1 row in unionid response, got " (.to-string n)
                  match (.first rows)
                    (:some row) (Result :ok row)
                    (:none)
                      Result :err $ unid-error |not_found "|expected exactly 1 row in unionid response, got 0"
          :schema $ quote $ Fn UnidResponse
            -> $ Result (Map String UnidValue) UnidError
          :tests $ [] $ %{} 'TestEntry (:name |expect-single-row-0-1-2-and-first-row)
            :code $ quote $ do
              let
                  cols $ [] $ ColumnMeta :name |id :ty |int
                  row-a $ {} $ |id (UnidValue :int-str |9007199254740993)
                  row-b $ {} $ |id (UnidValue :int-str |9007199254740994)
                  resp-0 $ UnidResponse :version 1 :request-id |r0 :message "|0 row(s)" :columns cols :rows (empty-row-list) :affected-rows None :upsert-action None :page None :idempotency None :schema None
                  resp-1 $ UnidResponse :version 1 :request-id |r1 :message "|1 row(s)" :columns cols :rows ([] row-a) :affected-rows None :upsert-action None :page None :idempotency None :schema None
                  resp-2 $ UnidResponse :version 1 :request-id |r2 :message "|2 row(s)" :columns cols :rows ([] row-a row-b) :affected-rows None :upsert-action None :page None :idempotency None :schema None
                assert= (first-row resp-0) None
                assert= (first-row resp-1) (Some row-a)
                assert= (first-row resp-2) (Some row-a)
                match (expect-single-row resp-0)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |not_found
                assert= (expect-single-row resp-1) (Result :ok row-a)
                match (expect-single-row resp-2)
                  (:ok _) (assert= true false)
                  (:err err)
                    assert= (:code err) |multiple_rows
                , true
        'first-row $ %{} 'CodeEntry
          :doc "|Return the first decoded wire row from a UnidResponse, or None when rows is empty."
          :code $ quote $ defn first-row (resp)
            .first $ :rows resp
          :schema $ quote $ Fn UnidResponse
            -> $ Option $ Map String UnidValue
        'introspect-request $ %{} 'CodeEntry
          :doc "|Build a protocol v1 introspection UnidRequest for kind ('schema', 'tables', 'types', or 'storage')."
          :code $ quote $ defn introspect-request (request-id kind)
            UnidRequest :version 1 :request-id request-id :query | :params (empty-unid-map) :idempotency-key None :page None :schema None :introspect $ Some kind
          :schema $ quote $ Fn String String (-> UnidRequest)
        'list-page-query-source $ %{} 'CodeEntry
          :doc "|Build a bounded Unionid page query with optional filter and sort clauses, always appending a 1-based inclusive 'take <start>..=<end>' clause."
          :code $ quote $ defn list-page-query-source (table filter-expr sort-expr page limit)
            let
                p0 $ [] $ str "|from " table
                p1 $ match filter-expr
                  (:none) p0
                  (:some raw)
                    let
                        trimmed $ .trim raw
                      if (.empty? trimmed) p0 $ .append p0 $ if (.starts-with? trimmed "|filter ") trimmed (str "|filter " trimmed)
                p2 $ match sort-expr
                  (:none) p1
                  (:some raw)
                    let
                        trimmed $ .trim raw
                      if (.empty? trimmed) p1 $ .append p1 $ if (.starts-with? trimmed "|sort ") trimmed (str "|sort " trimmed)
                p3 $ .append p2 $ take-page-clause page limit
              join-string p3 "|\n"
          :schema $ quote $ Fn String (Option String) (Option String) Number Number (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |bounded-page-query-syntax)
            :code $ quote $ do
              assert= (list-page-query-source |tasks None None 0 50) "|from tasks\ntake 1..=50"
              assert=
                list-page-query-source |tasks (Some "|status == $status") (Some |{-created_at}) 1 25
                , "|from tasks\nfilter status == $status\nsort {-created_at}\ntake 26..=50"
              assert=
                list-page-query-source |tasks (Some "|filter owner == $uid") (Some "|sort id") 0 10
                , "|from tasks\nfilter owner == $uid\nsort id\ntake 1..=10"
              assert=
                list-page-query-source |tasks (Some "|  ") (Some |) -2 0
                , "|from tasks\ntake 1..=1"
              , true
        'next-page-spec $ %{} 'CodeEntry
          :doc "|Build the forward continuation PageSpec from PageInfo when next-cursor is present."
          :code $ quote $ defn next-page-spec (info)
            match (:next-cursor info)
              (:none) None
              (:some cursor)
                Some $ page-after (:limit info) cursor
          :schema $ quote $ Fn PageInfo
            -> $ Option PageSpec
        'opt-json-number-field $ %{} 'CodeEntry
          :doc "|Extract an optional JSON number property (accepting omitted key or null as Option :none)."
          :code $ quote $ defn opt-json-number-field (obj key)
            match (.get obj key)
              (:none) (Result :ok None)
              (:some raw)
                match raw
                  (:null) (Result :ok None)
                  (:number n)
                    Result :ok $ Some n
                  _ $ Result :err $ str "|optional field '" key "|' must be a JSON number or null"
          :schema $ quote $ Fn (Map String JsonValue) String
            -> $ Result (Option Number) String
        'opt-json-string-field $ %{} 'CodeEntry
          :doc "|Extract an optional JSON string property (accepting omitted key or null as Option :none)."
          :code $ quote $ defn opt-json-string-field (obj key)
            match (.get obj key)
              (:none) (Result :ok None)
              (:some raw)
                match raw
                  (:null) (Result :ok None)
                  (:string s)
                    Result :ok $ Some s
                  _ $ Result :err $ str "|optional field '" key "|' must be a JSON string or null"
          :schema $ quote $ Fn (Map String JsonValue) String
            -> $ Result (Option String) String
        'page-after $ %{} 'CodeEntry
          :doc "|Construct a forward continuation PageSpec resuming strictly after cursor."
          :code $ quote $ defn page-after (limit cursor)
            PageSpec :limit limit :direction (PageDirection :forward) :cursor $ Some cursor
          :schema $ quote $ Fn Number String (-> PageSpec)
        'page-before $ %{} 'CodeEntry
          :doc "|Construct a backward continuation PageSpec resuming strictly before cursor."
          :code $ quote $ defn page-before (limit cursor)
            PageSpec :limit limit :direction (PageDirection :backward) :cursor $ Some cursor
          :schema $ quote $ Fn Number String (-> PageSpec)
        'page-direction->str $ %{} 'CodeEntry
          :doc "|Format PageDirection into its wire JSON string ('forward' or 'backward')."
          :code $ quote $ defn page-direction->str (dir)
            match dir
              (:forward) |forward
              (:backward) |backward
          :schema $ quote $ Fn PageDirection (-> String)
        'page-forward $ %{} 'CodeEntry
          :doc "|Construct a first-page forward PageSpec with the given row limit."
          :code $ quote $ defn page-forward (limit)
            PageSpec :limit limit :direction (PageDirection :forward) :cursor None
          :schema $ quote $ Fn Number (-> PageSpec)
        'page-spec->json $ %{} 'CodeEntry
          :doc "|Encode a PageSpec into its unionid v1 JSON object representation, omitting cursor when None."
          :code $ quote $ defn page-spec->json (spec)
            let
                base $ {}
                  |limit $ JsonValue :number $ :limit spec
                  |direction $ JsonValue :string $ page-direction->str (:direction spec)
                full $ match (:cursor spec)
                  (:none) base
                  (:some c)
                    .merge base $ {} $ |cursor (JsonValue :string c)
              JsonValue :object full
          :schema $ quote $ Fn PageSpec (-> JsonValue)
        'previous-page-spec $ %{} 'CodeEntry
          :doc "|Build the backward continuation PageSpec from PageInfo when previous-cursor is present."
          :code $ quote $ defn previous-page-spec (info)
            match (:previous-cursor info)
              (:none) None
              (:some cursor)
                Some $ page-before (:limit info) cursor
          :schema $ quote $ Fn PageInfo
            -> $ Option PageSpec
        'query-request $ %{} 'CodeEntry
          :doc "|Build a protocol v1 query or DML UnidRequest with empty parameters."
          :code $ quote $ defn query-request (request-id query)
            UnidRequest :version 1 :request-id request-id :query query :params (empty-unid-map) :idempotency-key None :page None :schema None :introspect None
          :schema $ quote $ Fn String String (-> UnidRequest)
        'replayed-write? $ %{} 'CodeEntry
          :doc "|Return true when a mutation UnidResponse carries IdempotencyInfo with :replayed set to true."
          :code $ quote $ defn replayed-write? (resp)
            match (:idempotency resp)
              (:none) false
              (:some info) (:replayed info)
          :schema $ quote $ Fn UnidResponse (-> Bool)
          :tests $ [] $ %{} 'TestEntry (:name |detect-idempotent-replay)
            :code $ quote $ do
              let
                  base-cols $ empty-column-list
                  base-rows $ empty-row-list
                  idem-false $ Some $ IdempotencyInfo :key |k-1 :digest |sha256:aaa :replayed false :committed-sequence |10 :durability |durable
                  idem-true $ Some $ IdempotencyInfo :key |k-1 :digest |sha256:aaa :replayed true :committed-sequence |10 :durability |durable
                  no-idem $ UnidResponse :version 1 :request-id |w0 :message |ok :columns base-cols :rows base-rows :affected-rows (Some 1) :upsert-action None :page None :idempotency None :schema None
                  first-commit $ UnidResponse :version 1 :request-id |w1 :message |ok :columns base-cols :rows base-rows :affected-rows (Some 1) :upsert-action (Some |inserted) :page None :idempotency idem-false :schema None
                  replayed-commit $ UnidResponse :version 1 :request-id |w2 :message |ok :columns base-cols :rows base-rows :affected-rows (Some 1) :upsert-action (Some |inserted) :page None :idempotency idem-true :schema None
                assert= (replayed-write? no-idem) false
                assert= (replayed-write? first-commit) false
                assert= (replayed-write? replayed-commit) true
                , true
        'request->json $ %{} 'CodeEntry
          :doc "|Convert a UnidRequest into its canonical unionid v1 JsonValue envelope."
          :code $ quote $ defn request->json (req)
            let
                base $ {}
                  |version $ JsonValue :number $ :version req
                  |request_id $ JsonValue :string $ :request-id req
                  |query $ JsonValue :string $ :query req
                  |params $ JsonValue :object $ .map-values (:params req) unid-value->json
                with-idem $ match (:idempotency-key req)
                  (:none) base
                  (:some k)
                    .merge base $ {} $ |idempotency_key (JsonValue :string k)
                with-pg $ match (:page req)
                  (:none) with-idem
                  (:some pg)
                    .merge with-idem $ {} $ |page (page-spec->json pg)
                with-sch $ match (:schema req)
                  (:none) with-pg
                  (:some sch)
                    .merge with-pg $ {} $ |schema (schema-identity->json sch)
                with-intro $ match (:introspect req)
                  (:none) with-sch
                  (:some kind)
                    .merge with-sch $ {} $ |introspect (JsonValue :string kind)
              JsonValue :object with-intro
          :schema $ quote $ Fn UnidRequest (-> JsonValue)
        'require-json-number-field $ %{} 'CodeEntry
          :doc "|Extract a required JSON number property from a JSON object map."
          :code $ quote $ defn require-json-number-field (obj key)
            match (.get obj key)
              (:none)
                Result :err $ str "|missing required number field '" key |'
              (:some raw)
                match raw
                  (:number n) (Result :ok n)
                  _ $ Result :err $ str "|field '" key "|' must be a JSON number"
          :schema $ quote $ Fn (Map String JsonValue) String
            -> $ Result Number String
        'schema-identity->json $ %{} 'CodeEntry
          :doc "|Encode a SchemaIdentity into its unionid v1 JSON object representation."
          :code $ quote $ defn schema-identity->json (schema)
            JsonValue :object $ {}
              |revision $ JsonValue :number $ :revision schema
              |hash $ JsonValue :string $ :hash schema
          :schema $ quote $ Fn SchemaIdentity (-> JsonValue)
        'script-request $ %{} 'CodeEntry
          :doc "|Build a protocol v1 multi-statement atomic script UnidRequest by joining statements with newlines."
          :code $ quote $ defn script-request (request-id statements)
            query-request request-id $ join-string statements "|\n"
          :schema $ quote $ Fn String (List String) (-> UnidRequest)
          :tests $ [] $ %{} 'TestEntry (:name |join-atomic-script-statements)
            :code $ quote $ do
              let
                  empty-stmts $ assert-type ([]) (List String)
                  single-req $ script-request |s-1 $ [] "|from accounts"
                  multi-req $ ->
                    script-request |s-2 $ [] "|insert users {id: $uid, name: $name}" "|insert many starter_items $items" "|expect affected == 2"
                    with-params $ {}
                      |uid $ UnidValue :int-str |7
                      |name $ UnidValue :text |Ada
                    with-idempotency-key |seed-user-7
                  empty-req $ script-request |s-0 empty-stmts
                assert= (:query empty-req) |
                assert= (:query single-req) "|from accounts"
                assert= (:query multi-req) "|insert users {id: $uid, name: $name}\ninsert many starter_items $items\nexpect affected == 2"
                assert= (:idempotency-key multi-req) (Some |seed-user-7)
                assert=
                  .get (:params multi-req) |uid
                  Some $ UnidValue :int-str |7
                assert=
                  .get (:params multi-req) |name
                  Some $ UnidValue :text |Ada
                assert=
                  json:parse $ encode-request multi-req
                  Result :ok $ request->json multi-req
                , true
        'str->page-direction $ %{} 'CodeEntry
          :doc "|Parse wire JSON page direction ('forward' or 'backward') into PageDirection."
          :code $ quote $ defn str->page-direction (s)
            match s
              |forward $ Result :ok $ PageDirection :forward
              |backward $ Result :ok $ PageDirection :backward
              _ $ Result :err $ str "|invalid page direction: " s
          :schema $ quote $ Fn String
            -> $ Result PageDirection String
        'take-page-clause $ %{} 'CodeEntry
          :doc "|Build a 1-based inclusive Unionid range clause 'take <start>..=<end>' from 0-based page and limit (clamping page >= 0 and limit >= 1)."
          :code $ quote $ defn take-page-clause (page limit)
            let
                safe-page $ if (< page 0) 0 $ floor page
                safe-limit $ if (< limit 1) 1 $ floor limit
                start $ + (* safe-page safe-limit) 1
                end $ + start $ - safe-limit 1
              str "|take " (safe-int->decimal-str start) |..= $ safe-int->decimal-str end
          :schema $ quote $ Fn Number Number (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |page-range-clamping)
            :code $ quote $ do
              assert= (take-page-clause 0 50) "|take 1..=50"
              assert= (take-page-clause 1 50) "|take 51..=100"
              assert= (take-page-clause 2 20) "|take 41..=60"
              assert= (take-page-clause -3 10) "|take 1..=10"
              assert= (take-page-clause 1 0) "|take 2..=2"
              assert= (take-page-clause -1 -5) "|take 1..=1"
              , true
        'unid-error $ %{} 'CodeEntry
          :doc "|Construct a UnidError with code and message and no constraint/hint metadata."
          :code $ quote $ defn unid-error (code message)
            UnidError :code code :message message :constraint None :hint None
          :schema $ quote $ Fn String String (-> UnidError)
        'unid-error-full $ %{} 'CodeEntry
          :doc "|Construct a UnidError with explicit optional constraint and hint fields."
          :code $ quote $ defn unid-error-full (code message constraint hint)
            UnidError :code code :message message :constraint constraint :hint hint
          :schema $ quote $ Fn String String (Option String) (Option String) (-> UnidError)
        'with-idempotency-key $ %{} 'CodeEntry
          :doc "|Attach an idempotency_key (1..=256 UTF-8 bytes) for replay-safe mutation retries."
          :code $ quote $ defn with-idempotency-key (req key)
            UnidRequest :version (:version req) :request-id (:request-id req) :query (:query req) :params (:params req) :idempotency-key (Some key) :page (:page req) :schema (:schema req) :introspect $ :introspect req
          :schema $ quote $ Fn UnidRequest String (-> UnidRequest)
        'with-page $ %{} 'CodeEntry
          :doc "|Attach a structured PageSpec to a read-only pipeline UnidRequest."
          :code $ quote $ defn with-page (req page)
            UnidRequest :version (:version req) :request-id (:request-id req) :query (:query req) :params (:params req) :idempotency-key (:idempotency-key req) :page (Some page) :schema (:schema req) :introspect $ :introspect req
          :schema $ quote $ Fn UnidRequest PageSpec (-> UnidRequest)
        'with-param $ %{} 'CodeEntry
          :doc "|Return a new UnidRequest with one named typed UnidValue parameter bound."
          :code $ quote $ defn with-param (req name val)
            let
                merged $ .merge (:params req)
                  {} $ name val
              UnidRequest :version (:version req) :request-id (:request-id req) :query (:query req) :params merged :idempotency-key (:idempotency-key req) :page (:page req) :schema (:schema req) :introspect $ :introspect req
          :schema $ quote $ Fn UnidRequest String UnidValue (-> UnidRequest)
        'with-params $ %{} 'CodeEntry
          :doc "|Return a new UnidRequest merging extra-params into the existing typed parameter map."
          :code $ quote $ defn with-params (req extra-params)
            let
                merged $ .merge (:params req) extra-params
              UnidRequest :version (:version req) :request-id (:request-id req) :query (:query req) :params merged :idempotency-key (:idempotency-key req) :page (:page req) :schema (:schema req) :introspect $ :introspect req
          :schema $ quote $ Fn UnidRequest (Map String UnidValue) (-> UnidRequest)
          :tests $ [] $ %{} 'TestEntry (:name |merge-multiple-and-override-params)
            :code $ quote $ do
              let
                  base $ ->
                    query-request |req-params "|update accounts | filter id == $id | set balance = $balance"
                    with-param |id $ UnidValue :int-str |1
                    with-param |balance $ UnidValue :int-str |10
                    with-idempotency-key |idem-params
                  updated $ with-params base $ {}
                    |balance $ UnidValue :int-str |99
                    |note $ UnidValue :text |adjusted
                  unchanged $ with-params updated $ empty-unid-map
                assert= (:request-id updated) |req-params
                assert= (:idempotency-key updated) (Some |idem-params)
                assert=
                  .get (:params updated) |id
                  Some $ UnidValue :int-str |1
                assert=
                  .get (:params updated) |balance
                  Some $ UnidValue :int-str |99
                assert=
                  .get (:params updated) |note
                  Some $ UnidValue :text |adjusted
                assert= unchanged updated
                assert=
                  json:parse $ encode-request updated
                  Result :ok $ request->json updated
                , true
        'with-schema $ %{} 'CodeEntry
          :doc "|Attach a SchemaIdentity precondition (checked before parsing/execution; mismatch returns E_SCHEMA_CHANGED)."
          :code $ quote $ defn with-schema (req schema)
            UnidRequest :version (:version req) :request-id (:request-id req) :query (:query req) :params (:params req) :idempotency-key (:idempotency-key req) :page (:page req) :schema (Some schema) :introspect $ :introspect req
          :schema $ quote $ Fn UnidRequest SchemaIdentity (-> UnidRequest)
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.protocol $ :require
          unionid.wire :refer $ UnidValue empty-unid-map unid-value->json json-map->unid-map require-json-string-field require-json-bool-field require-json-array-field safe-int->decimal-str row-opt-int unid-int-str unid-null unid-none unid-text
    'unionid.wasi $ %{} 'FileEntry
      :defs $ {}
        'UnidClientConfig $ %{} 'CodeEntry
          :doc "|WASI outbound HTTP client configuration for a named unionid service upstream."
          :code $ quote $ defstruct UnidClientConfig (:upstream String)
            :bearer-token $ Option String
            :timeout-ms UInt32
            :max-response-bytes UInt32
          :schema $ quote StructDef
        'UpstreamErr $ %{} 'CodeEntry
          :doc "|Closed outbound HTTP failure variant returned by calcit:http/upstream@0.1.0."
          :code $ quote $ defenum UpstreamErr (:capability-denied) (:deadline) (:invalid-limit) (:invalid-target) (:request-too-large) (:response-too-large) (:transport String)
          :schema $ quote EnumDef
        'UpstreamHeader $ %{} 'CodeEntry
          :doc "|Raw byte-preserving HTTP header record for calcit:http/upstream@0.1.0."
          :code $ quote $ defstruct UpstreamHeader (:name String) (:value Buffer)
          :schema $ quote StructDef
        'UpstreamMethod $ %{} 'CodeEntry
          :doc "|Closed HTTP method variant for calcit:http/upstream@0.1.0."
          :code $ quote $ defenum UpstreamMethod (:get) (:post)
          :schema $ quote EnumDef
        'UpstreamResp $ %{} 'CodeEntry
          :doc "|Bounded HTTP response record returned by calcit:http/upstream@0.1.0."
          :code $ quote $ defstruct UpstreamResp (:body Buffer)
            :headers $ List unionid.wasi/UpstreamHeader
            :status UInt16
          :schema $ quote StructDef
        'build-health-headers $ %{} 'CodeEntry
          :doc "|Construct HTTP headers for GET /v1/health including optional Bearer authorization."
          :code $ quote $ defn build-health-headers (cfg)
            let
                base $ [] $ UpstreamHeader :name |Accept :value (.to-utf8-bytes |application/json)
              match (:bearer-token cfg)
                (:none) base
                (:some token)
                  .append base $ UpstreamHeader :name |Authorization :value $ .to-utf8-bytes (str "|Bearer " token)
          :schema $ quote $ Fn UnidClientConfig
            -> $ List UpstreamHeader
        'build-query-headers $ %{} 'CodeEntry
          :doc "|Construct HTTP headers for POST /v1/query including optional Bearer authorization."
          :code $ quote $ defn build-query-headers (cfg)
            let
                base $ []
                  UpstreamHeader :name |Content-Type :value $ .to-utf8-bytes |application/json
                  UpstreamHeader :name |Accept :value $ .to-utf8-bytes |application/json
              match (:bearer-token cfg)
                (:none) base
                (:some token)
                  .append base $ UpstreamHeader :name |Authorization :value $ .to-utf8-bytes (str "|Bearer " token)
          :schema $ quote $ Fn UnidClientConfig
            -> $ List UpstreamHeader
        'decode-non-2xx-error $ %{} 'CodeEntry
          :doc "|Decode a non-2xx HTTP status and body into a structured UnidError, preserving server JSON error payloads such as 401 E_UNAUTHORIZED."
          :code $ quote $ defn decode-non-2xx-error (status body-text)
            let
                parsed-err $ match (json:parse body-text)
                  (:err _) None
                  (:ok doc)
                    match doc
                      (:object obj)
                        if (.contains-key? obj |error)
                          Some $ decode-failed-envelope obj
                          , None
                      _ None
              match parsed-err
                (:some structured) structured
                (:none)
                  if (= status 401) (unid-error |E_UNAUTHORIZED "|HTTP 401 Unauthorized")
                    if (= status 413) (unid-error |E_REQUEST_TOO_LARGE "|HTTP 413 Payload Too Large")
                      if
                        and (>= status 400) (< status 500)
                        unid-error |E_HTTP_CLIENT $ str "|HTTP " (.to-string status) "| client error: " body-text
                        if (>= status 500)
                          unid-error |E_HTTP_SERVER $ str "|HTTP " (.to-string status) "| server error: " body-text
                          unid-error |E_HTTP_STATUS $ str "|unexpected HTTP status " $ .to-string status
          :schema $ quote $ Fn UInt16 String (-> UnidError)
        'decode-upstream-health-result $ %{} 'CodeEntry
          :doc "|Decode a raw UpstreamResp/UpstreamErr result for GET /v1/health into Result<HealthStatus, UnidError>."
          :code $ quote $ defn decode-upstream-health-result (res)
            match res
              (:err up-err)
                Result :err $ upstream-err->unid-error up-err
              (:ok resp)
                match
                  .to-utf8 $ :body resp
                  (:err utf8-msg)
                    Result :err $ unid-error |E_PROTOCOL_UTF8 $ str "|invalid UTF-8 in HTTP health body: " utf8-msg
                  (:ok body-text)
                    let
                        status $ :status resp
                      if
                        and (>= status 200) (< status 300)
                        decode-health body-text
                        Result :err $ decode-non-2xx-error status body-text
          :schema $ quote $ Fn (Result UpstreamResp UpstreamErr)
            -> $ Result HealthStatus UnidError
        'decode-upstream-query-result $ %{} 'CodeEntry
          :doc "|Decode a raw UpstreamResp/UpstreamErr result for POST /v1/query into Result<UnidResponse, UnidError>."
          :code $ quote $ defn decode-upstream-query-result (res)
            match res
              (:err up-err)
                Result :err $ upstream-err->unid-error up-err
              (:ok resp)
                match
                  .to-utf8 $ :body resp
                  (:err utf8-msg)
                    Result :err $ unid-error |E_PROTOCOL_UTF8 $ str "|invalid UTF-8 in HTTP response body: " utf8-msg
                  (:ok body-text)
                    let
                        status $ :status resp
                      if
                        and (>= status 200) (< status 300)
                        decode-response body-text
                        Result :err $ decode-non-2xx-error status body-text
          :schema $ quote $ Fn (Result UpstreamResp UpstreamErr)
            -> $ Result UnidResponse UnidError
          :tests $ [] $ %{} 'TestEntry (:name |upstream-status-and-error-mapping)
            :code $ quote $ do
              let
                  empty-headers $ []
                  s401 $ match (number->uint16 401)
                    (:ok n) n
                    (:err e) (raise e)
                  s502 $ match (number->uint16 502)
                    (:ok n) n
                    (:err e) (raise e)
                  s200 $ match (number->uint16 200)
                    (:ok n) n
                    (:err e) (raise e)
                  unauth-resp $ UpstreamResp :body
                    .to-utf8-bytes "|{\"version\":1,\"ok\":false,\"error\":{\"code\":\"E_UNAUTHORIZED\",\"message\":\"missing or invalid bearer token\"}}"
                    , :headers empty-headers :status s401
                  server-err-resp $ UpstreamResp :body (.to-utf8-bytes "|bad gateway") :headers empty-headers :status s502
                  health-ok-resp $ UpstreamResp :body (.to-utf8-bytes "|{\"version\":1,\"ok\":true,\"read_only\":false}") :headers empty-headers :status s200
                assert=
                  decode-upstream-query-result $ Result :ok unauth-resp
                  Result :err $ unid-error |E_UNAUTHORIZED "|missing or invalid bearer token"
                match
                  decode-upstream-query-result $ Result :ok server-err-resp
                  (:ok _) (assert= true false)
                  (:err e)
                    assert= (:code e) |E_HTTP_SERVER
                match
                  decode-upstream-query-result $ Result :err $ UpstreamErr :deadline
                  (:ok _) (assert= true false)
                  (:err e)
                    assert= (:code e) |E_TIMEOUT
                assert=
                  decode-upstream-health-result $ Result :ok health-ok-resp
                  Result :ok $ HealthStatus :version 1 :ok true :read-only false
                , true
        'default-client-config $ %{} 'CodeEntry
          :doc "|Default client configuration targeting named upstream 'unionid' with 5000 ms timeout and 1 MiB response limit."
          :code $ quote $ defn default-client-config ()
            let
                timeout $ match (number->uint32 5000)
                  (:ok n) n
                  (:err e) (raise e)
                max-bytes $ match (number->uint32 1048576)
                  (:ok n) n
                  (:err e) (raise e)
              UnidClientConfig :upstream |unionid :bearer-token None :timeout-ms timeout :max-response-bytes max-bytes
          :schema $ quote $ Fn (-> UnidClientConfig)
        'execute $ %{} 'CodeEntry
          :doc "|Execute a typed unionid v1 UnidRequest over WASI outbound HTTP POST /v1/query."
          :code $ quote $ defn execute (cfg req)
            let
                headers $ build-query-headers cfg
                body-bytes $ .to-utf8-bytes $ encode-request req
                raw-res $ send-named-upstream (:upstream cfg) (UpstreamMethod :post) |/v1/query headers body-bytes (:timeout-ms cfg) (:max-response-bytes cfg)
              decode-upstream-query-result raw-res
          :schema $ quote $ Fn UnidClientConfig UnidRequest
            -> $ Result UnidResponse UnidError
        'health $ %{} 'CodeEntry
          :doc "|Probe unionid readiness and read-only status over WASI outbound HTTP GET /v1/health."
          :code $ quote $ defn health (cfg)
            let
                headers $ build-health-headers cfg
                empty-body $ .to-utf8-bytes |
                raw-res $ send-named-upstream (:upstream cfg) (UpstreamMethod :get) |/v1/health headers empty-body (:timeout-ms cfg) (:max-response-bytes cfg)
              decode-upstream-health-result raw-res
          :schema $ quote $ Fn UnidClientConfig
            -> $ Result HealthStatus UnidError
        'send-named-upstream $ %{} 'CodeEntry
          :doc "|Bounded WASI outbound HTTP call routed to a named allowlisted upstream in CALCIT_HTTP_UPSTREAMS."
          :code $ quote $ defwasm-import send-named-upstream (upstream method path headers body timeout-ms max-bytes) |calcit:http/upstream@0.1.0 |send-to
          :schema $ quote $ Fn String UpstreamMethod String (List UpstreamHeader) Buffer UInt32 UInt32
            -> $ Result UpstreamResp UpstreamErr
        'upstream-err->unid-error $ %{} 'CodeEntry
          :doc "|Translate a WASI UpstreamErr transport failure into a structured UnidError."
          :code $ quote $ defn upstream-err->unid-error (err)
            match err
              (:capability-denied)
                unid-error |E_UPSTREAM_CAPABILITY_DENIED "|upstream capability denied; check CALCIT_HTTP_UPSTREAMS allowlist"
              (:deadline) (unid-error |E_TIMEOUT "|upstream HTTP request timed out")
              (:invalid-limit)
                unid-error |E_UPSTREAM_INVALID_LIMIT "|invalid upstream timeout-ms or max-response-bytes limit"
              (:invalid-target)
                unid-error |E_UPSTREAM_INVALID_TARGET "|invalid upstream target, path, or restricted HTTP header"
              (:request-too-large) (unid-error |E_REQUEST_TOO_LARGE "|HTTP request body exceeds WASI upstream limit")
              (:response-too-large)
                unid-error |E_RESPONSE_TOO_LARGE "|HTTP response body exceeds max-response-bytes limit"
              (:transport msg)
                unid-error |E_TRANSPORT $ str "|upstream HTTP transport failure: " msg
          :schema $ quote $ Fn UpstreamErr (-> UnidError)
        'with-bearer-token $ %{} 'CodeEntry
          :doc "|Return a new UnidClientConfig attaching an HTTP Authorization Bearer token."
          :code $ quote $ defn with-bearer-token (cfg token)
            UnidClientConfig :upstream (:upstream cfg) :bearer-token (Some token) :timeout-ms (:timeout-ms cfg) :max-response-bytes $ :max-response-bytes cfg
          :schema $ quote $ Fn UnidClientConfig String (-> UnidClientConfig)
          :tests $ [] $ %{} 'TestEntry (:name |client-config-and-headers)
            :code $ quote $ do
              let
                  cfg0 $ default-client-config
                  cfg1 $ with-bearer-token (with-upstream cfg0 |unionid-primary) |secret-token-1
                  q-headers $ build-query-headers cfg1
                  h-headers $ build-health-headers cfg0
                assert= (:upstream cfg1) |unionid-primary
                assert= (:bearer-token cfg1) (Some |secret-token-1)
                assert= (.len q-headers) 3
                assert= (.len h-headers) 1
                , true
        'with-max-response-bytes $ %{} 'CodeEntry
          :doc "|Return a new UnidClientConfig with an explicit response payload byte cap."
          :code $ quote $ defn with-max-response-bytes (cfg max-bytes)
            UnidClientConfig :upstream (:upstream cfg) :bearer-token (:bearer-token cfg) :timeout-ms (:timeout-ms cfg) :max-response-bytes max-bytes
          :schema $ quote $ Fn UnidClientConfig UInt32 (-> UnidClientConfig)
        'with-timeout-ms $ %{} 'CodeEntry
          :doc "|Return a new UnidClientConfig with an explicit request timeout in milliseconds."
          :code $ quote $ defn with-timeout-ms (cfg timeout-ms)
            UnidClientConfig :upstream (:upstream cfg) :bearer-token (:bearer-token cfg) :timeout-ms timeout-ms :max-response-bytes $ :max-response-bytes cfg
          :schema $ quote $ Fn UnidClientConfig UInt32 (-> UnidClientConfig)
        'with-upstream $ %{} 'CodeEntry
          :doc "|Return a new UnidClientConfig targeting a specific named upstream in CALCIT_HTTP_UPSTREAMS."
          :code $ quote $ defn with-upstream (cfg upstream)
            UnidClientConfig :upstream upstream :bearer-token (:bearer-token cfg) :timeout-ms (:timeout-ms cfg) :max-response-bytes $ :max-response-bytes cfg
          :schema $ quote $ Fn UnidClientConfig String (-> UnidClientConfig)
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.wasi $ :require
          unionid.protocol :refer $ UnidRequest UnidResponse UnidError HealthStatus encode-request decode-response decode-health decode-failed-envelope unid-error
    'unionid.wire $ %{} 'FileEntry
      :defs $ {}
        'UnidValue $ %{} 'CodeEntry
          :doc "|Lossless recursive unionid v1 typed wire value ADT preserving 64-bit decimal i64 strings, explicit Option/null distinction, tuple/list shapes, and nominal type_id/variant_id metadata."
          :code $ quote $ defenum UnidValue (:null) (:bool Bool) (:int-str String) (:float-str String) (:text String)
            :option $ Option unionid.wire/UnidValue
            :list $ List unionid.wire/UnidValue
            :tuple $ List unionid.wire/UnidValue
            :record $ Map String unionid.wire/UnidValue
            :variant String String $ List unionid.wire/UnidValue
            :named String unionid.wire/UnidValue
          :schema $ quote EnumDef
        'UnidVariant $ %{} 'CodeEntry
          :doc "|Decoded variant payload returned by row-variant after peeling any server-returned :named wrapper."
          :code $ quote $ defstruct UnidVariant (:name String) (:variant-id String)
            :args $ List unionid.wire/UnidValue
          :schema $ quote StructDef
        'all-ascii-digits? $ %{} 'CodeEntry
          :doc "|Return true when every element in chars is an ASCII decimal digit."
          :code $ quote $ defn all-ascii-digits? (chars)
            loop
                xs chars
              match (destruct-list xs)
                (:none) true
                (:some ch tail)
                  match (ascii-digit->int ch)
                    (:none) false
                    (:some _) (recur tail)
          :schema $ quote $ Fn (List String) (-> Bool)
        'ascii-digit->int $ %{} 'CodeEntry
          :doc "|Convert a single ASCII digit character ('0'..'9') into its numeric value 0..9."
          :code $ quote $ defn ascii-digit->int (ch)
            if
              = (.len ch) 1
              let
                  code $ .get-char-code ch
                if
                  and (>= code 48) (<= code 57)
                  Some $ - code 48
                  , None
              , None
          :schema $ quote $ Fn String
            -> $ Option Number
        'empty-json-list $ %{} 'CodeEntry
          :doc "|Return a statically typed empty List of JsonValue."
          :code $ quote $ defn empty-json-list () ([])
          :schema $ quote $ Fn
            -> $ List JsonValue
        'empty-json-map $ %{} 'CodeEntry
          :doc "|Return a statically typed empty Map of String to JsonValue."
          :code $ quote $ defn empty-json-map () ({})
          :schema $ quote $ Fn
            -> $ Map String JsonValue
        'empty-unid-list $ %{} 'CodeEntry
          :doc "|Return a statically typed empty List of UnidValue."
          :code $ quote $ defn empty-unid-list () ([])
          :schema $ quote $ Fn
            -> $ List UnidValue
        'empty-unid-map $ %{} 'CodeEntry
          :doc "|Return a statically typed empty Map of String to UnidValue."
          :code $ quote $ defn empty-unid-map () ({})
          :schema $ quote $ Fn
            -> $ Map String UnidValue
        'json->unid-value $ %{} 'CodeEntry
          :doc "|Decode a unionid v1 wire JsonValue into a lossless UnidValue."
          :code $ quote $ defn json->unid-value (raw)
            match raw
              (:object obj)
                match (require-json-string-field obj |type)
                  (:err msg) (Result :err msg)
                  (:ok tag)
                    match tag
                      |null $ if
                        = (.len obj) 1
                        Result :ok $ UnidValue :null
                        Result :err "|null wire value must not contain extra fields"
                      |bool $ if
                        = (.len obj) 2
                        .map (require-json-bool-field obj |value) unid-bool
                        Result :err "|bool wire value must contain only 'type' and 'value'"
                      |int $ if
                        = (.len obj) 2
                        match (require-json-string-field obj |value)
                          (:err msg) (Result :err msg)
                          (:ok s)
                            if (valid-i64-str? s)
                              Result :ok $ UnidValue :int-str s
                              Result :err $ str "|int wire value must be a base-10 i64 string: " s
                        Result :err "|int wire value must contain only 'type' and 'value'"
                      |float $ if
                        = (.len obj) 2
                        match (require-json-string-field obj |value)
                          (:err msg) (Result :err msg)
                          (:ok s)
                            match (parse-finite-float s)
                              (:err msg) (Result :err msg)
                              (:ok _)
                                Result :ok $ UnidValue :float-str s
                        Result :err "|float wire value must contain only 'type' and 'value'"
                      |text $ if
                        = (.len obj) 2
                        .map (require-json-string-field obj |value) unid-text
                        Result :err "|text wire value must contain only 'type' and 'value'"
                      |option $ if
                        = (.len obj) 2
                        match (.get obj |value)
                          (:none)
                            Result :err "|missing required field 'value' on option wire value"
                          (:some inner-json)
                            match inner-json
                              (:null)
                                Result :ok $ UnidValue :option None
                              _ $ match (json->unid-value inner-json)
                                (:err msg) (Result :err msg)
                                (:ok inner-val)
                                  Result :ok $ UnidValue :option $ Some inner-val
                        Result :err "|option wire value must contain only 'type' and 'value'"
                      |list $ if
                        = (.len obj) 2
                        match (require-json-array-field obj |items)
                          (:err msg) (Result :err msg)
                          (:ok items-json)
                            .map (json-list->unid-list items-json) unid-list
                        Result :err "|list wire value must contain only 'type' and 'items'"
                      |tuple $ if
                        = (.len obj) 2
                        match (require-json-array-field obj |items)
                          (:err msg) (Result :err msg)
                          (:ok items-json)
                            .map (json-list->unid-list items-json) unid-tuple
                        Result :err "|tuple wire value must contain only 'type' and 'items'"
                      |record $ if
                        = (.len obj) 2
                        match (require-json-object-field obj |fields)
                          (:err msg) (Result :err msg)
                          (:ok fields-json)
                            .map (json-map->unid-map fields-json) unid-record
                        Result :err "|record wire value must contain only 'type' and 'fields'"
                      |variant $ if
                        = (.len obj) 4
                        match (require-json-string-field obj |name)
                          (:err msg) (Result :err msg)
                          (:ok name)
                            match (require-json-string-field obj |variant_id)
                              (:err msg) (Result :err msg)
                              (:ok variant-id)
                                if (valid-u64-str? variant-id)
                                  match (require-json-array-field obj |args)
                                    (:err msg) (Result :err msg)
                                    (:ok args-json)
                                      match (json-list->unid-list args-json)
                                        (:err msg) (Result :err msg)
                                        (:ok args)
                                          Result :ok $ UnidValue :variant name variant-id args
                                  Result :err $ str "|variant_id must be a base-10 u64 string: " variant-id
                        Result :err "|variant wire value must contain 'type', 'name', 'variant_id', and 'args'"
                      |named $ if
                        = (.len obj) 3
                        match (require-json-string-field obj |type_id)
                          (:err msg) (Result :err msg)
                          (:ok type-id)
                            if (valid-u64-str? type-id)
                              match (.get obj |value)
                                (:none)
                                  Result :err "|missing required field 'value' on named wire value"
                                (:some inner-json)
                                  match (json->unid-value inner-json)
                                    (:err msg) (Result :err msg)
                                    (:ok inner-val)
                                      Result :ok $ UnidValue :named type-id inner-val
                              Result :err $ str "|type_id must be a base-10 u64 string: " type-id
                        Result :err "|named wire value must contain 'type', 'type_id', and 'value'"
                      _ $ Result :err $ str "|unsupported unionid v1 wire type tag: " tag
              _ $ Result :err "|unionid v1 wire value must be a JSON object with explicit 'type'"
          :schema $ quote $ Fn JsonValue
            -> $ Result UnidValue String
          :tests $ [] $ %{} 'TestEntry (:name |composite-adt-and-validation)
            :code $ quote $ do
              let
                  composite $ unid-record $ {}
                    |null_col $ unid-null
                    |opt_none $ unid-none
                    |opt_some $ unid-some $ unid-text |present
                    |flag $ unid-bool true
                    |ratio $ unid-float-str |1.25
                    |items $ unid-list $ [] (unid-int 1) (unid-int 2)
                    |pair $ unid-tuple $ [] (unid-int-str |9007199254740993) (unid-text |x)
                    |client_state $ unid-unit-variant |Inbox
                    |catalog_state $ unid-named |9 $ unid-variant-id |Running |17
                      [] $ unid-int 3
                  wire-text $ json:stringify $ unid-value->json composite
                  reparsed $ match (json:parse wire-text)
                    (:ok j) (json->unid-value j)
                    (:err msg) (Result :err msg)
                  bad-overflow $ JsonValue :object $ {}
                    |type $ JsonValue :string |int
                    |value $ JsonValue :string |9223372036854775808
                  bad-v2-tag $ JsonValue :object $ {}
                    |type $ JsonValue :string |uuid
                    |value $ JsonValue :string |00000000-0000-0000-0000-000000000000
                  bad-null-extra $ JsonValue :object $ {}
                    |type $ JsonValue :string |null
                    |value $ JsonValue :null
                assert= reparsed $ Result :ok composite
                assert=
                  .err? $ json->unid-value bad-overflow
                  , true
                assert=
                  .err? $ json->unid-value bad-v2-tag
                  , true
                assert=
                  .err? $ json->unid-value bad-null-extra
                  , true
                , true
        'json-list->unid-list $ %{} 'CodeEntry
          :doc "|Decode a JSON array of wire values into a List of UnidValue."
          :code $ quote $ defn json-list->unid-list (items)
            loop
                xs items
                acc $ empty-unid-list
              match (destruct-list xs)
                (:none) (Result :ok acc)
                (:some item tail)
                  match (json->unid-value item)
                    (:err msg) (Result :err msg)
                    (:ok decoded)
                      recur tail $ .append acc decoded
          :schema $ quote $ Fn (List JsonValue)
            -> $ Result (List UnidValue) String
        'json-map->unid-map $ %{} 'CodeEntry
          :doc "|Decode a JSON object of wire values into a Map of String to UnidValue."
          :code $ quote $ defn json-map->unid-map (fields)
            loop
                remaining fields
                acc $ empty-unid-map
              match (.destruct remaining)
                (:none) (Result :ok acc)
                (:some k raw rest-fields)
                  match (json->unid-value raw)
                    (:err msg)
                      Result :err $ str "|in field '" k "|': " msg
                    (:ok decoded)
                      recur rest-fields $ .merge acc $ {} (k decoded)
          :schema $ quote $ Fn (Map String JsonValue)
            -> $ Result (Map String UnidValue) String
        'map-decode-rows $ %{} 'CodeEntry
          :doc "|Decode a list of wire rows sequentially using a typed row decoder, returning the first failure prefixed with its 0-based row index."
          :code $ quote $ defn map-decode-rows (rows decoder)
            loop
                xs rows
                idx 0
                acc $ assert-type ([]) (List T)
              match (destruct-list xs)
                (:none) (Result :ok acc)
                (:some row tail)
                  match (decoder row)
                    (:ok item)
                      recur tail (+ idx 1) (.append acc item)
                    (:err msg)
                      Result :err $ str "|row " (.to-string idx) "|: " msg
          :schema $ quote $ Fn
            List $ Map String UnidValue
            Fn (Map String UnidValue)
              -> $ Result T String
            -> $ Result (List T) String
            :generics T
          :tests $ [] $ %{} 'TestEntry (:name |batch-row-decoding-and-short-circuit)
            :code $ quote $ do
              let
                  good-rows $ []
                    {} $ |id $ unid-int 10
                    {} $ |id $ unid-int 20
                  bad-rows $ []
                    {} $ |id $ unid-int 10
                    {} $ |id $ unid-text |bad
                  decode-id $ fn (r)
                    fn-type $ Fn (Map String UnidValue)
                      -> $ Result Number String
                    row-safe-int r |id
                assert= (map-decode-rows good-rows decode-id)
                  Result :ok $ [] 10 20
                assert=
                  .err? $ map-decode-rows bad-rows decode-id
                  , true
                , true
        'parse-finite-float $ %{} 'CodeEntry
          :doc "|Parse a finite decimal float string, rejecting whitespace-padded, NaN, and infinite values."
          :code $ quote $ defn parse-finite-float (s)
            if
              or (.empty? s) (.blank? s)
                not $ = s $ .trim s "| "
              Result :err $ str "|invalid float string: " s
              match (.parse-float s)
                (:err msg)
                  Result :err $ str "|invalid float string: " msg
                (:ok n)
                  if
                    = (- n n) 0
                    Result :ok $ if (= n 0) 0 n
                    Result :err $ str "|float value must be finite: " s
          :schema $ quote $ Fn String
            -> $ Result Number String
        'parse-safe-int $ %{} 'CodeEntry
          :doc "|Parse a base-10 integer string strictly within the IEEE-754 safe integer range ±9007199254740991."
          :code $ quote $ defn parse-safe-int (s)
            if (.empty? s) (Result :err "|empty integer string")
              let
                  neg? $ .starts-with? s |-
                  digits $ if neg? (.strip-prefix s |-) s
                if (.empty? digits)
                  Result :err $ str "|invalid integer string: " s
                  loop
                      xs $ .chars digits
                      acc 0
                    match (destruct-list xs)
                      (:none)
                        Result :ok $ if
                          or (not neg?) (= acc 0)
                          , acc $ - 0 acc
                      (:some ch tail)
                        match (ascii-digit->int ch)
                          (:none)
                            Result :err $ str "|invalid integer string: " s
                          (:some d)
                            if
                              or (> acc 900719925474099)
                                and (= acc 900719925474099) (> d 1)
                              Result :err $ str "|integer exceeds safe 53-bit range ±9007199254740991: " s
                              recur tail $ + (* acc 10) d
          :schema $ quote $ Fn String
            -> $ Result Number String
        'require-json-array-field $ %{} 'CodeEntry
          :doc "|Extract a required JSON array property from a JSON object map."
          :code $ quote $ defn require-json-array-field (obj key)
            match (.get obj key)
              (:none)
                Result :err $ str "|missing required array field '" key |'
              (:some raw)
                match raw
                  (:array xs) (Result :ok xs)
                  _ $ Result :err $ str "|field '" key "|' must be a JSON array"
          :schema $ quote $ Fn (Map String JsonValue) String
            -> $ Result (List JsonValue) String
        'require-json-bool-field $ %{} 'CodeEntry
          :doc "|Extract a required JSON boolean property from a JSON object map."
          :code $ quote $ defn require-json-bool-field (obj key)
            match (.get obj key)
              (:none)
                Result :err $ str "|missing required bool field '" key |'
              (:some raw)
                match raw
                  (:bool b) (Result :ok b)
                  _ $ Result :err $ str "|field '" key "|' must be a JSON boolean"
          :schema $ quote $ Fn (Map String JsonValue) String
            -> $ Result Bool String
        'require-json-object-field $ %{} 'CodeEntry
          :doc "|Extract a required JSON object property from a JSON object map."
          :code $ quote $ defn require-json-object-field (obj key)
            match (.get obj key)
              (:none)
                Result :err $ str "|missing required object field '" key |'
              (:some raw)
                match raw
                  (:object m) (Result :ok m)
                  _ $ Result :err $ str "|field '" key "|' must be a JSON object"
          :schema $ quote $ Fn (Map String JsonValue) String
            -> $ Result (Map String JsonValue) String
        'require-json-string-field $ %{} 'CodeEntry
          :doc "|Extract a required JSON string property from a JSON object map."
          :code $ quote $ defn require-json-string-field (obj key)
            match (.get obj key)
              (:none)
                Result :err $ str "|missing required string field '" key |'
              (:some raw)
                match raw
                  (:string s) (Result :ok s)
                  _ $ Result :err $ str "|field '" key "|' must be a JSON string"
          :schema $ quote $ Fn (Map String JsonValue) String
            -> $ Result String String
        'row-bool $ %{} 'CodeEntry
          :doc "|Extract a Bool from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-bool (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:bool b) (Result :ok b)
                  _ $ Result :err $ str "|column '" col "|' is not a bool wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result Bool String
        'row-field $ %{} 'CodeEntry
          :doc "|Look up a raw UnidValue column from a decoded response row."
          :code $ quote $ defn row-field (row col)
            match (.get row col)
              (:some v) (Result :ok v)
              (:none)
                Result :err $ str "|missing row column '" col |'
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result UnidValue String
        'row-float $ %{} 'CodeEntry
          :doc "|Extract a finite float Number from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-float (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:float-str s) (parse-finite-float s)
                  _ $ Result :err $ str "|column '" col "|' is not a float wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result Number String
        'row-int-str $ %{} 'CodeEntry
          :doc "|Extract a lossless 64-bit decimal i64 string from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-int-str (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:int-str s) (Result :ok s)
                  _ $ Result :err $ str "|column '" col "|' is not an int wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result String String
        'row-list $ %{} 'CodeEntry
          :doc "|Extract a List<UnidValue> from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-list (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:list xs) (Result :ok xs)
                  _ $ Result :err $ str "|column '" col "|' is not a list wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (List UnidValue) String
        'row-opt-bool $ %{} 'CodeEntry
          :doc "|Extract an optional Bool from row column col, returning Result :ok None for missing, null, or Option None values."
          :code $ quote $ defn row-opt-bool (row col)
            match (.get row col)
              (:none) (Result :ok None)
              (:some v)
                match (unwrap-opt-value v)
                  (:none) (Result :ok None)
                  (:some u)
                    match u
                      (:bool b)
                        Result :ok $ Some b
                      _ $ Result :err $ str "|column '" col "|' is not an optional bool wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (Option Bool) String
          :tests $ [] $ %{} 'TestEntry (:name |optional-bool-decoding)
            :code $ quote $ do
              let
                  row $ {}
                    |null_col $ unid-null
                    |none_col $ unid-none
                    |some_col $ unid-some $ unid-bool true
                    |direct_col $ unid-bool false
                    |named_col $ unid-named |11 $ unid-some
                      unid-named |12 $ unid-bool true
                    |wrong_col $ unid-text |true
                assert= (row-opt-bool row |missing_col) (Result :ok None)
                assert= (row-opt-bool row |null_col) (Result :ok None)
                assert= (row-opt-bool row |none_col) (Result :ok None)
                assert= (row-opt-bool row |some_col)
                  Result :ok $ Some true
                assert= (row-opt-bool row |direct_col)
                  Result :ok $ Some false
                assert= (row-opt-bool row |named_col)
                  Result :ok $ Some true
                assert=
                  .err? $ row-opt-bool row |wrong_col
                  , true
                , true
        'row-opt-float $ %{} 'CodeEntry
          :doc "|Extract an optional finite float Number from row column col, returning Result :ok None for missing, null, or Option None values."
          :code $ quote $ defn row-opt-float (row col)
            match (.get row col)
              (:none) (Result :ok None)
              (:some v)
                match (unwrap-opt-value v)
                  (:none) (Result :ok None)
                  (:some u)
                    match u
                      (:float-str s)
                        match (parse-finite-float s)
                          (:ok n)
                            Result :ok $ Some n
                          (:err msg) (Result :err msg)
                      _ $ Result :err $ str "|column '" col "|' is not an optional float wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (Option Number) String
          :tests $ [] $ %{} 'TestEntry (:name |optional-float-decoding)
            :code $ quote $ do
              let
                  row $ {}
                    |null_col $ unid-null
                    |none_col $ unid-none
                    |some_col $ unid-some $ unid-float 3.5
                    |direct_col $ unid-float -1.25
                    |named_col $ unid-named |11 $ unid-some
                      unid-named |12 $ unid-float-str |2.5
                    |wrong_col $ unid-text |oops
                    |nan_col $ unid-some $ unid-float-str |NaN
                assert= (row-opt-float row |missing_col) (Result :ok None)
                assert= (row-opt-float row |null_col) (Result :ok None)
                assert= (row-opt-float row |none_col) (Result :ok None)
                assert= (row-opt-float row |some_col)
                  Result :ok $ Some 3.5
                assert= (row-opt-float row |direct_col)
                  Result :ok $ Some -1.25
                assert= (row-opt-float row |named_col)
                  Result :ok $ Some 2.5
                assert=
                  .err? $ row-opt-float row |wrong_col
                  , true
                assert=
                  .err? $ row-opt-float row |nan_col
                  , true
                , true
        'row-opt-int $ %{} 'CodeEntry
          :doc "|Extract an optional IEEE-754 safe integer from row column col, returning Result :ok None for missing, null, or Option None values."
          :code $ quote $ defn row-opt-int (row col)
            match (.get row col)
              (:none) (Result :ok None)
              (:some v)
                match (unwrap-opt-value v)
                  (:none) (Result :ok None)
                  (:some u)
                    match u
                      (:int-str s)
                        match (parse-safe-int s)
                          (:ok n)
                            Result :ok $ Some n
                          (:err msg) (Result :err msg)
                      _ $ Result :err $ str "|column '" col "|' is not an optional int wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (Option Number) String
          :tests $ [] $ %{} 'TestEntry (:name |optional-int-decoding)
            :code $ quote $ do
              let
                  row $ {}
                    |null_col $ unid-null
                    |none_col $ unid-none
                    |some_col $ unid-some $ unid-int-str |42
                    |direct_col $ unid-int-str |-7
                    |named_col $ unid-named |11 $ unid-some
                      unid-named |12 $ unid-int-str |99
                    |wrong_col $ unid-text |oops
                    |big_col $ unid-some $ unid-int-str |9007199254740993
                assert= (row-opt-int row |missing_col) (Result :ok None)
                assert= (row-opt-int row |null_col) (Result :ok None)
                assert= (row-opt-int row |none_col) (Result :ok None)
                assert= (row-opt-int row |some_col)
                  Result :ok $ Some 42
                assert= (row-opt-int row |direct_col)
                  Result :ok $ Some -7
                assert= (row-opt-int row |named_col)
                  Result :ok $ Some 99
                assert=
                  .err? $ row-opt-int row |wrong_col
                  , true
                assert=
                  .err? $ row-opt-int row |big_col
                  , true
                , true
        'row-opt-str $ %{} 'CodeEntry
          :doc "|Extract an optional text String from row column col, returning Result :ok None for missing, null, or Option None values."
          :code $ quote $ defn row-opt-str (row col)
            match (.get row col)
              (:none) (Result :ok None)
              (:some v)
                match (unwrap-opt-value v)
                  (:none) (Result :ok None)
                  (:some u)
                    match u
                      (:text s)
                        Result :ok $ Some s
                      _ $ Result :err $ str "|column '" col "|' is not an optional text wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (Option String) String
          :tests $ [] $ %{} 'TestEntry (:name |optional-str-decoding)
            :code $ quote $ do
              let
                  row $ {}
                    |null_col $ unid-null
                    |none_col $ unid-none
                    |some_col $ unid-some $ unid-text |hello
                    |direct_col $ unid-text |world
                    |named_col $ unid-named |11 $ unid-some
                      unid-named |12 $ unid-text |wrapped
                    |wrong_col $ unid-int-str |123
                assert= (row-opt-str row |missing_col) (Result :ok None)
                assert= (row-opt-str row |null_col) (Result :ok None)
                assert= (row-opt-str row |none_col) (Result :ok None)
                assert= (row-opt-str row |some_col)
                  Result :ok $ Some |hello
                assert= (row-opt-str row |direct_col)
                  Result :ok $ Some |world
                assert= (row-opt-str row |named_col)
                  Result :ok $ Some |wrapped
                assert=
                  .err? $ row-opt-str row |wrong_col
                  , true
                , true
        'row-option $ %{} 'CodeEntry
          :doc "|Extract an Option<UnidValue> from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-option (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:option opt) (Result :ok opt)
                  _ $ Result :err $ str "|column '" col "|' is not an option wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (Option UnidValue) String
        'row-record $ %{} 'CodeEntry
          :doc "|Extract a Map<String, UnidValue> record from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-record (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:record fields) (Result :ok fields)
                  _ $ Result :err $ str "|column '" col "|' is not a record wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (Map String UnidValue) String
        'row-safe-int $ %{} 'CodeEntry
          :doc "|Extract an IEEE-754 safe integer (±9007199254740991) from row column col, failing on values beyond 53-bit precision."
          :code $ quote $ defn row-safe-int (row col)
            match (row-int-str row col)
              (:err msg) (Result :err msg)
              (:ok s) (parse-safe-int s)
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result Number String
          :tests $ [] $ %{} 'TestEntry (:name |safe-53bit-boundary)
            :code $ quote $ do
              let
                  row $ {}
                    |max_safe $ unid-int-str |9007199254740991
                    |min_safe $ unid-int-str |-9007199254740991
                    |beyond_safe $ unid-int-str |9007199254740993
                    |named_int $ unid-named |7 $ unid-int-str |42
                assert= (row-safe-int row |max_safe) (Result :ok 9007199254740991)
                assert= (row-safe-int row |min_safe) (Result :ok -9007199254740991)
                assert= (row-safe-int row |named_int) (Result :ok 42)
                assert=
                  .err? $ row-safe-int row |beyond_safe
                  , true
                assert= (row-int-str row |beyond_safe) (Result :ok |9007199254740993)
                , true
        'row-text $ %{} 'CodeEntry
          :doc "|Extract a text String from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-text (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:text s) (Result :ok s)
                  _ $ Result :err $ str "|column '" col "|' is not a text wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result String String
        'row-tuple $ %{} 'CodeEntry
          :doc "|Extract tuple elements as List<UnidValue> from row column col, peeling any :named wrapper."
          :code $ quote $ defn row-tuple (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:tuple xs) (Result :ok xs)
                  _ $ Result :err $ str "|column '" col "|' is not a tuple wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result (List UnidValue) String
        'row-variant $ %{} 'CodeEntry
          :doc "|Extract a UnidVariant (:name, :variant-id, :args) from row column col, automatically peeling any server-returned :named enum wrapper."
          :code $ quote $ defn row-variant (row col)
            match (row-field row col)
              (:err msg) (Result :err msg)
              (:ok v)
                match (unwrap-named v)
                  (:variant name vid args)
                    Result :ok $ UnidVariant :name name :variant-id vid :args args
                  _ $ Result :err $ str "|column '" col "|' is not a variant wire value"
          :schema $ quote $ Fn (Map String UnidValue) String
            -> $ Result UnidVariant String
          :tests $ [] $ %{} 'TestEntry (:name |row-extractors-with-named-enum)
            :code $ quote $ do
              let
                  row $ {}
                    |title $ unid-text |ship-client
                    |done $ unid-bool false
                    |score $ unid-float-str |2.5
                    |note $ unid-some $ unid-text |ready
                    |tags $ unid-list $ [] (unid-text |wasi)
                    |coords $ unid-tuple $ [] (unid-int 10) (unid-int 20)
                    |meta $ unid-named |15 $ unid-record
                      {} $ |owner $ unid-text |alice
                    |status $ unid-named |9 $ unid-variant-id |Running |17
                      [] $ unid-int 2
                assert= (row-text row |title) (Result :ok |ship-client)
                assert= (row-bool row |done) (Result :ok false)
                assert= (row-float row |score) (Result :ok 2.5)
                assert= (row-option row |note)
                  Result :ok $ Some $ unid-text |ready
                assert= (row-list row |tags)
                  Result :ok $ [] $ unid-text |wasi
                assert= (row-tuple row |coords)
                  Result :ok $ [] (unid-int 10) (unid-int 20)
                assert= (row-record row |meta)
                  Result :ok $ {} $ |owner (unid-text |alice)
                assert= (row-variant row |status)
                  Result :ok $ UnidVariant :name |Running :variant-id |17 :args $ [] (unid-int 2)
                assert=
                  .err? $ row-text row |missing
                  , true
                assert=
                  .err? $ row-bool row |title
                  , true
                , true
        'safe-int->decimal-str $ %{} 'CodeEntry
          :doc "|Format an IEEE-754 safe integer into an exact base-10 string without scientific notation."
          :code $ quote $ defn safe-int->decimal-str (n)
            if (= n 0) |0 $ if
              and (.integer? n) (>= n -9007199254740991) (<= n 9007199254740991)
              let
                  neg? $ < n 0
                  mag $ if neg? (- 0 n) n
                  digits $ loop
                      rem-val mag
                      acc |
                    if (= rem-val 0) acc $ let
                        q $ floor $ / rem-val 10
                        d $ - rem-val $ * q 10
                        ch $ .slice |0123456789 d $ Some (+ d 1)
                      recur q $ str ch acc
                if neg? (str |- digits) digits
              .to-string n
          :schema $ quote $ Fn Number (-> String)
        'strip-leading-zeros $ %{} 'CodeEntry
          :doc "|Strip redundant leading '0' characters from a non-empty digit string, keeping a single '0' for zero."
          :code $ quote $ defn strip-leading-zeros (digits)
            loop
                cur digits
              if
                and
                  > (.len cur) 1
                  .starts-with? cur |0
                recur $ .strip-prefix cur |0
                , cur
          :schema $ quote $ Fn String (-> String)
        'unid-bool $ %{} 'CodeEntry (:doc "|Construct a UnidValue :bool wire value.")
          :code $ quote $ defn unid-bool (b) (UnidValue :bool b)
          :schema $ quote $ Fn Bool (-> UnidValue)
        'unid-float $ %{} 'CodeEntry
          :doc "|Construct a UnidValue :float-str from a finite Number."
          :code $ quote $ defn unid-float (n)
            UnidValue :float-str $ if (= n 0) |0 $ .to-string n
          :schema $ quote $ Fn Number (-> UnidValue)
        'unid-float-str $ %{} 'CodeEntry
          :doc "|Construct a lossless UnidValue :float-str directly from a decimal string."
          :code $ quote $ defn unid-float-str (s) (UnidValue :float-str s)
          :schema $ quote $ Fn String (-> UnidValue)
        'unid-int $ %{} 'CodeEntry
          :doc "|Construct a UnidValue :int-str from an IEEE-754 safe integer Number; for full 64-bit i64 values beyond ±9007199254740991, use unid-int-str."
          :code $ quote $ defn unid-int (n)
            UnidValue :int-str $ safe-int->decimal-str n
          :schema $ quote $ Fn Number (-> UnidValue)
        'unid-int-str $ %{} 'CodeEntry
          :doc "|Construct a lossless 64-bit UnidValue :int-str directly from a base-10 decimal string."
          :code $ quote $ defn unid-int-str (s) (UnidValue :int-str s)
          :schema $ quote $ Fn String (-> UnidValue)
        'unid-list $ %{} 'CodeEntry (:doc "|Construct a UnidValue :list wire value.")
          :code $ quote $ defn unid-list (items) (UnidValue :list items)
          :schema $ quote $ Fn (List UnidValue) (-> UnidValue)
        'unid-named $ %{} 'CodeEntry
          :doc "|Wrap a UnidValue in a nominal catalog :named envelope with decimal type_id."
          :code $ quote $ defn unid-named (type-id inner) (UnidValue :named type-id inner)
          :schema $ quote $ Fn String UnidValue (-> UnidValue)
        'unid-none $ %{} 'CodeEntry
          :doc "|Construct an absent UnidValue :option (None), distinct from UnidValue :null."
          :code $ quote $ defn unid-none () (UnidValue :option None)
          :schema $ quote $ Fn (-> UnidValue)
        'unid-null $ %{} 'CodeEntry (:doc "|Construct a UnidValue :null wire value.")
          :code $ quote $ defn unid-null () (UnidValue :null)
          :schema $ quote $ Fn (-> UnidValue)
        'unid-opt-bool $ %{} 'CodeEntry
          :doc "|Encode an Option<Bool> as UnidValue :option (:none or :some :bool)."
          :code $ quote $ defn unid-opt-bool (opt)
            match opt
              (:none) (unid-none)
              (:some b)
                unid-some $ unid-bool b
          :schema $ quote $ Fn (Option Bool) (-> UnidValue)
        'unid-opt-float $ %{} 'CodeEntry
          :doc "|Encode an Option<Number> finite float as UnidValue :option (:none or :some :float-str)."
          :code $ quote $ defn unid-opt-float (opt)
            match opt
              (:none) (unid-none)
              (:some n)
                unid-some $ unid-float n
          :schema $ quote $ Fn (Option Number) (-> UnidValue)
        'unid-opt-int $ %{} 'CodeEntry
          :doc "|Encode an Option<Number> safe integer as UnidValue :option (:none or :some :int-str)."
          :code $ quote $ defn unid-opt-int (opt)
            match opt
              (:none) (unid-none)
              (:some n)
                unid-some $ unid-int n
          :schema $ quote $ Fn (Option Number) (-> UnidValue)
        'unid-opt-text $ %{} 'CodeEntry
          :doc "|Encode an Option<String> as UnidValue :option (:none or :some :text)."
          :code $ quote $ defn unid-opt-text (opt)
            match opt
              (:none) (unid-none)
              (:some s)
                unid-some $ unid-text s
          :schema $ quote $ Fn (Option String) (-> UnidValue)
          :tests $ [] $ %{} 'TestEntry (:name |optional-scalar-encoders-roundtrip)
            :code $ quote $ do
              let
                  row $ {}
                    |a $ unid-opt-int $ Some 42
                    |b $ unid-opt-int None
                    |c $ unid-opt-float $ Some 1.5
                    |d $ unid-opt-bool $ Some false
                    |e $ unid-opt-text $ Some |hello
                    |f $ unid-opt-text None
                assert= (row-opt-int row |a)
                  Result :ok $ Some 42
                assert= (row-opt-int row |b) (Result :ok None)
                assert= (row-opt-float row |c)
                  Result :ok $ Some 1.5
                assert= (row-opt-bool row |d)
                  Result :ok $ Some false
                assert= (row-opt-str row |e)
                  Result :ok $ Some |hello
                assert= (row-opt-str row |f) (Result :ok None)
                , true
        'unid-record $ %{} 'CodeEntry
          :doc "|Construct a UnidValue :record wire value from named fields."
          :code $ quote $ defn unid-record (fields) (UnidValue :record fields)
          :schema $ quote $ Fn (Map String UnidValue) (-> UnidValue)
        'unid-some $ %{} 'CodeEntry (:doc "|Construct a present UnidValue :option (Some v).")
          :code $ quote $ defn unid-some (v)
            UnidValue :option $ Some v
          :schema $ quote $ Fn UnidValue (-> UnidValue)
        'unid-text $ %{} 'CodeEntry (:doc "|Construct a UnidValue :text wire value.")
          :code $ quote $ defn unid-text (s) (UnidValue :text s)
          :schema $ quote $ Fn String (-> UnidValue)
        'unid-tuple $ %{} 'CodeEntry (:doc "|Construct a UnidValue :tuple wire value.")
          :code $ quote $ defn unid-tuple (items) (UnidValue :tuple items)
          :schema $ quote $ Fn (List UnidValue) (-> UnidValue)
        'unid-unit-variant $ %{} 'CodeEntry
          :doc "|Construct a zero-argument ADT variant parameter with variant_id defaulted to \"0\" for server schema resolution."
          :code $ quote $ defn unid-unit-variant (name)
            UnidValue :variant name |0 $ empty-unid-list
          :schema $ quote $ Fn String (-> UnidValue)
        'unid-value->json $ %{} 'CodeEntry
          :doc "|Encode a UnidValue into its lossless unionid v1 JsonValue representation."
          :code $ quote $ defn unid-value->json (v)
            match v
              (:null)
                JsonValue :object $ {} $ |type (JsonValue :string |null)
              (:bool b)
                JsonValue :object $ {}
                  |type $ JsonValue :string |bool
                  |value $ JsonValue :bool b
              (:int-str s)
                JsonValue :object $ {}
                  |type $ JsonValue :string |int
                  |value $ JsonValue :string s
              (:float-str s)
                JsonValue :object $ {}
                  |type $ JsonValue :string |float
                  |value $ JsonValue :string s
              (:text s)
                JsonValue :object $ {}
                  |type $ JsonValue :string |text
                  |value $ JsonValue :string s
              (:option opt)
                JsonValue :object $ {}
                  |type $ JsonValue :string |option
                  |value $ match opt
                    (:none) (JsonValue :null)
                    (:some inner) (unid-value->json inner)
              (:list items)
                JsonValue :object $ {}
                  |type $ JsonValue :string |list
                  |items $ JsonValue :array $ .map items unid-value->json
              (:tuple items)
                JsonValue :object $ {}
                  |type $ JsonValue :string |tuple
                  |items $ JsonValue :array $ .map items unid-value->json
              (:record fields)
                JsonValue :object $ {}
                  |type $ JsonValue :string |record
                  |fields $ JsonValue :object $ .map-values fields unid-value->json
              (:variant name variant-id args)
                JsonValue :object $ {}
                  |type $ JsonValue :string |variant
                  |name $ JsonValue :string name
                  |variant_id $ JsonValue :string variant-id
                  |args $ JsonValue :array $ .map args unid-value->json
              (:named type-id inner)
                JsonValue :object $ {}
                  |type $ JsonValue :string |named
                  |type_id $ JsonValue :string type-id
                  |value $ unid-value->json inner
          :schema $ quote $ Fn UnidValue (-> JsonValue)
          :tests $ [] $ %{} 'TestEntry (:name |int64-precision-roundtrip)
            :code $ quote $ do
              let
                  beyond-53 $ unid-int-str |9007199254740993
                  min-i64 $ unid-int-str |-9223372036854775808
                  max-i64 $ unid-int-str |9223372036854775807
                  safe-neg $ unid-int -9007199254740991
                  encoded $ json:stringify $ unid-value->json beyond-53
                assert= (json:parse encoded)
                  Result :ok $ JsonValue :object $ {}
                    |type $ JsonValue :string |int
                    |value $ JsonValue :string |9007199254740993
                assert=
                  json->unid-value $ unid-value->json beyond-53
                  Result :ok beyond-53
                assert=
                  json->unid-value $ unid-value->json min-i64
                  Result :ok min-i64
                assert=
                  json->unid-value $ unid-value->json max-i64
                  Result :ok max-i64
                assert=
                  json->unid-value $ unid-value->json safe-neg
                  Result :ok $ unid-int-str |-9007199254740991
                , true
        'unid-variant $ %{} 'CodeEntry
          :doc "|Construct an ADT variant parameter with variant_id defaulted to \"0\" for server schema resolution."
          :code $ quote $ defn unid-variant (name args) (UnidValue :variant name |0 args)
          :schema $ quote $ Fn String (List UnidValue) (-> UnidValue)
        'unid-variant-id $ %{} 'CodeEntry
          :doc "|Construct a UnidValue :variant with an explicit decimal variant_id."
          :code $ quote $ defn unid-variant-id (name variant-id args) (UnidValue :variant name variant-id args)
          :schema $ quote $ Fn String String (List UnidValue) (-> UnidValue)
        'unwrap-named $ %{} 'CodeEntry
          :doc "|Peel outer :named catalog wrappers from a UnidValue."
          :code $ quote $ defn unwrap-named (v)
            loop
                cur v
              match cur
                (:named _ inner) (recur inner)
                _ cur
          :schema $ quote $ Fn UnidValue (-> UnidValue)
        'unwrap-named-deep $ %{} 'CodeEntry
          :doc "|Recursively peel all :named catalog wrappers from a UnidValue and its nested containers."
          :code $ quote $ defn unwrap-named-deep (v)
            let
                peeled $ unwrap-named v
              match peeled
                (:option opt)
                  match opt
                    (:none) (UnidValue :option None)
                    (:some inner)
                      UnidValue :option $ Some $ unwrap-named-deep inner
                (:list items)
                  UnidValue :list $ .map items unwrap-named-deep
                (:tuple items)
                  UnidValue :tuple $ .map items unwrap-named-deep
                (:record fields)
                  UnidValue :record $ .map-values fields unwrap-named-deep
                (:variant name vid args)
                  UnidValue :variant name vid $ .map args unwrap-named-deep
                _ peeled
          :schema $ quote $ Fn UnidValue (-> UnidValue)
          :tests $ [] $ %{} 'TestEntry (:name |peel-catalog-wrappers)
            :code $ quote $ do
              let
                  wrapped $ unid-named |12 $ unid-named |9
                    unid-record $ {} $ |state
                      unid-named |4 $ unid-unit-variant |Pending
                  top-peeled $ unwrap-named wrapped
                  deep-peeled $ unwrap-named-deep wrapped
                assert= top-peeled $ unid-record $ {}
                  |state $ unid-named |4 $ unid-unit-variant |Pending
                assert= deep-peeled $ unid-record $ {}
                  |state $ unid-unit-variant |Pending
                , true
        'unwrap-opt-value $ %{} 'CodeEntry
          :doc "|Unwrap :named and :option/:null layers from a UnidValue, returning None for null or Option None and Some inner otherwise."
          :code $ quote $ defn unwrap-opt-value (v)
            let
                cur $ unwrap-named v
              match cur
                (:null) None
                (:option opt)
                  match opt
                    (:none) None
                    (:some inner)
                      let
                          unwrapped $ unwrap-named inner
                        match unwrapped
                          (:null) None
                          _ $ Some unwrapped
                _ $ Some cur
          :schema $ quote $ Fn UnidValue
            -> $ Option UnidValue
        'valid-i64-str? $ %{} 'CodeEntry
          :doc "|Validate that a string is a canonical base-10 signed 64-bit integer within [-9223372036854775808, 9223372036854775807]."
          :code $ quote $ defn valid-i64-str? (s)
            if (.empty? s) false $ let
                neg? $ .starts-with? s |-
                digits $ if neg? (.strip-prefix s |-) s
              if (.empty? digits) false $ if
                all-ascii-digits? $ .chars digits
                let
                    trimmed $ strip-leading-zeros digits
                    n $ .len trimmed
                    bound $ if neg? |9223372036854775808 |9223372036854775807
                  if (< n 19) true $ if (> n 19) false $ <= (.compare trimmed bound) 0
                , false
          :schema $ quote $ Fn String (-> Bool)
        'valid-u64-str? $ %{} 'CodeEntry
          :doc "|Validate that a string is a base-10 unsigned 64-bit integer within [0, 18446744073709551615]."
          :code $ quote $ defn valid-u64-str? (s)
            if (.empty? s) false $ if
              all-ascii-digits? $ .chars s
              let
                  trimmed $ strip-leading-zeros s
                  n $ .len trimmed
                if (< n 20) true $ if (> n 20) false $ <= (.compare trimmed |18446744073709551615) 0
              , false
          :schema $ quote $ Fn String (-> Bool)
      :ns $ %{} 'NsEntry $ :code
        quote $ ns unionid.wire
