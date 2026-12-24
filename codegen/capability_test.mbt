///|
let sample_capability_schema_json : String =
  #|{
  #|  "version": 1,
  #|  "name": "host_capabilities_v1",
  #|  "error_codes": ["unsupported", "permission_denied", "invalid_input", "io_error"],
  #|  "plugins": [
  #|    {
  #|      "name": "SecureStoragePlugin",
  #|      "methods": [
  #|        {
  #|          "name": "get",
  #|          "kind": "secure_storage.get",
  #|          "params": [
  #|            { "name": "key", "wire": "key", "type": "string", "required": true }
  #|          ]
  #|        }
  #|      ]
  #|    },
  #|    {
  #|      "name": "StoreKitPlugin",
  #|      "methods": [
  #|        {
  #|          "name": "purchase",
  #|          "kind": "iap.purchase",
  #|          "params": [
  #|            { "name": "productId", "wire": "product_id", "type": "string", "required": true }
  #|          ]
  #|        }
  #|      ]
  #|    }
  #|  ],
  #|  "streams": [
  #|    {
  #|      "name": "HttpStream",
  #|      "kind": "http.stream",
  #|      "params": [
  #|        { "name": "url", "wire": "url", "type": "string", "required": true },
  #|        { "name": "headers", "wire": "headers", "type": "string_map", "required": false }
  #|      ]
  #|    }
  #|  ]
  #|}

///|
test "parse_capability_schema parses plugins and streams" {
  let schema = match @codegen.parse_capability_schema(sample_capability_schema_json) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
  assert_eq(schema.version, 1)
  assert_eq(schema.name, "host_capabilities_v1")
  assert_eq(schema.error_codes.length(), 4)
  assert_eq(schema.plugins.length(), 2)
  assert_eq(schema.streams.length(), 1)
  assert_eq(schema.plugins[0].methods[0].kind, "secure_storage.get")
  assert_eq(schema.streams[0].kind, "http.stream")
}

///|
test "parse_capability_schema rejects duplicate capability kinds" {
  let dup_json =
    #|{
    #|  "version": 1,
    #|  "name": "dup",
    #|  "error_codes": ["unsupported"],
    #|  "plugins": [
    #|    {
    #|      "name": "A",
    #|      "methods": [
    #|        { "name": "one", "kind": "dup.kind", "params": [] },
    #|        { "name": "two", "kind": "dup.kind", "params": [] }
    #|      ]
    #|    }
    #|  ]
    #|}
  match @codegen.parse_capability_schema(dup_json) {
    Err(msg) => assert_true(msg.contains("duplicate capability kind"))
    Ok(_) => fail("expected duplicate kind error")
  }
}

///|
test "emit_capabilities emits Swift, Kotlin, and TypeScript contracts" {
  let schema = match @codegen.parse_capability_schema(sample_capability_schema_json) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
  let swift = @codegen.emit_capabilities_swift(schema)
  assert_true(swift.contains("enum DengCapabilityErrorCode: String"))
  assert_true(swift.contains("case permissionDenied = \"permission_denied\""))
  assert_true(swift.contains("static let secureStorageGet = \"secure_storage.get\""))
  assert_true(swift.contains("static let httpStream = \"http.stream\""))
  assert_true(swift.contains("protocol DengSecureStoragePlugin: Sendable"))
  assert_true(swift.contains("func get(key: String) async -> JSONValue"))
  assert_true(swift.contains("func purchase(productId: String) async -> JSONValue"))

  let kt = @codegen.emit_capabilities_kotlin(schema)
  assert_true(kt.contains("enum class DengCapabilityErrorCode(val wire: String)"))
  assert_true(kt.contains("const val SECURE_STORAGE_GET = \"secure_storage.get\""))
  assert_true(kt.contains("const val HTTP_STREAM = \"http.stream\""))
  assert_true(kt.contains("interface DengSecureStoragePlugin"))
  assert_true(kt.contains("suspend fun get(key: String): JSONObject"))
  assert_true(kt.contains("suspend fun purchase(productId: String): JSONObject"))

  let ts = @codegen.emit_capabilities_ts(schema)
  assert_true(ts.contains("export const DENG_CAPABILITY_ERROR_CODES"))
  assert_true(ts.contains("export type DengCapabilityEnvelope<T = unknown>"))
  assert_true(ts.contains("SECURE_STORAGE_GET: \"secure_storage.get\""))
  assert_true(ts.contains("HTTP_STREAM: \"http.stream\""))
  assert_true(ts.contains("export interface DengSecureStoragePlugin"))
  assert_true(ts.contains("get(key: string): Promise<DengCapabilityEnvelope>;"))
}
