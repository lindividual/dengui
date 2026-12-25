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
  #|            { "name": "productId", "wire": "product_id", "type": "string", "required": true },
  #|            { "name": "quantity", "type": "int" },
  #|            { "name": "sandbox", "type": "bool", "required": false },
  #|            { "name": "metadata", "type": "string_map", "required": false },
  #|            { "name": "extra", "type": "json", "required": false }
  #|          ]
  #|        },
  #|        {
  #|          "name": "restore",
  #|          "kind": "iap.restore"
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
  #|    },
  #|    {
  #|      "name": "PingStream",
  #|      "kind": "ping.stream"
  #|    }
  #|  ]
  #|}

///|
test "parse_capability_schema parses plugins and streams" {
  let schema = match
    @codegen.parse_capability_schema(sample_capability_schema_json) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
  assert_eq(schema.version, 1)
  assert_eq(schema.name, "host_capabilities_v1")
  assert_eq(schema.error_codes.length(), 4)
  assert_eq(schema.plugins.length(), 2)
  assert_eq(schema.streams.length(), 2)
  assert_eq(schema.plugins[0].methods[0].kind, "secure_storage.get")
  assert_eq(schema.plugins[1].methods[0].params.length(), 5)
  assert_eq(schema.plugins[1].methods[0].params[1].wire, "quantity")
  assert_eq(schema.plugins[1].methods[0].params[1].required, true)
  assert_eq(schema.plugins[1].methods[1].params.length(), 0)
  assert_eq(schema.streams[0].kind, "http.stream")
  assert_eq(schema.streams[1].params.length(), 0)
}

///|
test "parse_capability_schema rejects duplicate capability kinds and malformed inputs" {
  let bad_inputs : Array[(String, String)] = [
    ("not json", "invalid JSON"),
    ("[]", "must be an object"),
    ("{\"name\":\"x\"}", "missing version"),
    ("{\"version\":0,\"name\":\"x\"}", "'version' must be >= 1"),
    ("{\"version\":\"1\",\"name\":\"x\"}", "version"),
    ("{\"version\":1,\"name\":\"\"}", "missing non-empty 'name'"),
    ("{\"version\":1,\"name\":\"x\"}", "missing 'error_codes'"),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":\"bad\"}", "'error_codes' must be an array",
    ),
    ("{\"version\":1,\"name\":\"x\",\"error_codes\":[\"\"]}", "error_codes"),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[]}", "'plugins' must be a non-empty array",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[1]}", "plugin must be an object",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"\"}]}",
      "plugin missing non-empty 'name'",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[]}]}",
      "'methods' must be a non-empty array",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[1]}]}",
      "method must be an object",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"\"}]}]}",
      "method missing non-empty 'name'",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"\"}]}]}",
      "missing non-empty 'kind'",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\",\"params\":\"bad\"}]}]}",
      "'params' must be an array",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\",\"params\":[1]}]}]}",
      "param must be an object",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\",\"params\":[{\"name\":\"\"}]}]}]}",
      "param missing non-empty 'name'",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\",\"params\":[{\"name\":\"k\",\"wire\":1,\"type\":\"string\"}]}]}]}",
      "wire must be a non-empty string",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\",\"params\":[{\"name\":\"k\",\"type\":\"float\"}]}]}]}",
      "unsupported 'type'",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\",\"params\":[{\"name\":\"k\",\"type\":\"string\",\"required\":1}]}]}]}",
      "required must be a boolean",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"one\",\"kind\":\"dup.k\"},{\"name\":\"two\",\"kind\":\"dup.k\"}]}]}",
      "duplicate capability kind",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\"}]}],\"streams\":\"bad\"}",
      "'streams' must be an array",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\"}]}],\"streams\":[1]}",
      "stream must be an object",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\"}]}],\"streams\":[{\"name\":\"\"}]}",
      "stream missing non-empty 'name'",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\"}]}],\"streams\":[{\"name\":\"S\",\"kind\":\"\"}]}",
      "missing non-empty 'kind'",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\"}]}],\"streams\":[{\"name\":\"S\",\"kind\":\"a.b\"}]}",
      "duplicate capability kind",
    ),
    (
      "{\"version\":1,\"name\":\"x\",\"error_codes\":[\"e\"],\"plugins\":[{\"name\":\"P\",\"methods\":[{\"name\":\"m\",\"kind\":\"a.b\"}]}],\"streams\":[{\"name\":\"S\",\"kind\":\"s.k\",\"params\":\"bad\"}]}",
      "'params' must be an array",
    ),
  ]
  for pair in bad_inputs {
    match @codegen.parse_capability_schema(pair.0) {
      Err(msg) =>
        assert_true(
          msg.contains(pair.1),
          msg="expected '\{pair.1}' in '\{msg}'",
        )
      Ok(_) => fail("expected error '\{pair.1}' for input: \{pair.0}")
    }
  }
}

///|
test "emit_capabilities emits Swift, Kotlin, and TypeScript contracts for all param types" {
  let schema = match
    @codegen.parse_capability_schema(sample_capability_schema_json) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
  let swift = @codegen.emit_capabilities_swift(schema)
  assert_true(swift.contains("enum DengCapabilityErrorCode: String"))
  assert_true(swift.contains("case permissionDenied = \"permission_denied\""))
  assert_true(
    swift.contains("static let secureStorageGet = \"secure_storage.get\""),
  )
  assert_true(swift.contains("static let httpStream = \"http.stream\""))
  assert_true(swift.contains("protocol DengSecureStoragePlugin: Sendable"))
  assert_true(swift.contains("func get(key: String) async -> JSONValue"))
  assert_true(
    swift.contains(
      "func purchase(productId: String, quantity: Int, sandbox: Bool?, metadata: [String: String]?, extra: JSONValue?) async -> JSONValue",
    ),
  )

  let kt = @codegen.emit_capabilities_kotlin(schema)
  assert_true(
    kt.contains("enum class DengCapabilityErrorCode(val wire: String)"),
  )
  assert_true(
    kt.contains("const val SECURE_STORAGE_GET = \"secure_storage.get\""),
  )
  assert_true(kt.contains("const val HTTP_STREAM = \"http.stream\""))
  assert_true(kt.contains("interface DengSecureStoragePlugin"))
  assert_true(kt.contains("suspend fun get(key: String): JSONObject"))
  assert_true(
    kt.contains(
      "suspend fun purchase(productId: String, quantity: Int, sandbox: Boolean? = null, metadata: Map<String, String>? = null, extra: Any? = null): JSONObject",
    ),
  )

  let ts = @codegen.emit_capabilities_ts(schema)
  assert_true(ts.contains("export const DENG_CAPABILITY_ERROR_CODES"))
  assert_true(ts.contains("export type DengCapabilityEnvelope<T = unknown>"))
  assert_true(ts.contains("SECURE_STORAGE_GET: \"secure_storage.get\""))
  assert_true(ts.contains("HTTP_STREAM: \"http.stream\""))
  assert_true(ts.contains("export interface DengSecureStoragePlugin"))
  assert_true(ts.contains("get(key: string): Promise<DengCapabilityEnvelope>;"))
  assert_true(
    ts.contains(
      "purchase(productId: string, quantity: number, sandbox?: boolean, metadata?: Record<string, string>, extra?: unknown): Promise<DengCapabilityEnvelope>;",
    ),
  )
  assert_true(ts.contains("export type DengCapabilityKind"))
  assert_true(ts.contains("export interface DengCapabilityPluginRegistry"))
  assert_true(swift.contains("enum DengCapabilityRegistrar"))
  assert_true(
    swift.contains(
      "static func registerStoreKitPlugin(on runtime: EffectRuntime, plugin: (any DengStoreKitPlugin)?)",
    ),
  )
  assert_true(kt.contains("object DengCapabilityRegistrar"))
  assert_true(
    kt.contains(
      "fun registerStoreKitPlugin(runtime: EffectRuntime, plugin: DengStoreKitPlugin?)",
    ),
  )
}

///|
test "capability codegen supports double and string_array params and emits MoonBit builders" {
  let raw =
    #|{
    #|  "version": 1,
    #|  "name": "extended_caps",
    #|  "error_codes": ["unsupported", "invalid_input", "io_error"],
    #|  "plugins": [
    #|    {
    #|      "name": "LocationPlugin",
    #|      "methods": [
    #|        {
    #|          "name": "requestFix",
    #|          "kind": "location.fix",
    #|          "params": [
    #|            { "name": "accuracyMeters", "wire": "accuracy_meters", "type": "double", "required": true },
    #|            { "name": "providers", "wire": "providers", "type": "string_array", "required": false },
    #|            { "name": "tags", "wire": "tags", "type": "string_array", "required": true },
    #|            { "name": "timeoutSec", "wire": "timeout_sec", "type": "double", "required": false }
    #|          ]
    #|        }
    #|      ]
    #|    }
    #|  ],
    #|  "streams": [
    #|    {
    #|      "name": "SensorStream",
    #|      "kind": "sensor.stream",
    #|      "params": [
    #|        { "name": "channels", "wire": "channels", "type": "string_array", "required": true },
    #|        { "name": "rateHz", "wire": "rate_hz", "type": "double", "required": false }
    #|      ]
    #|    }
    #|  ]
    #|}
  let schema = match @codegen.parse_capability_schema(raw) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
  let swift = @codegen.emit_capabilities_swift(schema)
  assert_true(swift.contains("accuracyMeters: Double"))
  assert_true(swift.contains("providers: [String]?"))
  assert_true(swift.contains("tags: [String]"))
  assert_true(swift.contains("timeoutSec: Double?"))
  assert_true(swift.contains("accuracyMeters.isFinite"))

  let kt = @codegen.emit_capabilities_kotlin(schema)
  assert_true(kt.contains("accuracyMeters: Double"))
  assert_true(kt.contains("providers: List<String>? = null"))
  assert_true(kt.contains("tags: List<String>"))
  assert_true(kt.contains("timeoutSec: Double? = null"))

  let ts = @codegen.emit_capabilities_ts(schema)
  assert_true(ts.contains("accuracyMeters: number"))
  assert_true(ts.contains("providers?: string[]"))
  assert_true(ts.contains("tags: string[]"))

  let mbt = @codegen.emit_capabilities_moonbit(schema)
  assert_true(
    mbt.contains("pub let cap_location_fix : String = \"location.fix\""),
  )
  assert_true(
    mbt.contains("pub let cap_sensor_stream : String = \"sensor.stream\""),
  )
  assert_true(mbt.contains("pub fn[Event] effect_location_plugin_request_fix("))
  assert_true(mbt.contains("accuracy_meters : Double,"))
  assert_true(mbt.contains("providers? : Array[String],"))
  assert_true(mbt.contains("tags : Array[String],"))
  assert_true(mbt.contains("timeout_sec? : Double,"))
  assert_true(
    mbt.contains(
      "@core.effect_capability(\"location.fix\", payload, on_result)",
    ),
  )
  assert_true(mbt.contains("pub fn[Event] sub_sensor_stream("))
  assert_true(
    mbt.contains(
      "@core.sub_capability(key, \"sensor.stream\", payload, on_event)",
    ),
  )
}
