///|
fn must_parse_strings(raw : String) -> @i18n.StringSpec raise {
  match @i18n.parse_strings(raw) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
}

///|
fn find_pair(pairs : Array[(String, String)], key : String) -> String? {
  for p in pairs {
    if p.0 == key {
      return Some(p.1)
    }
  }
  None
}

///|
test "parse_strings and audit_strings succeed on multi-locale spec and emit all targets" {
  let raw =
    #|{
    #|  "name": "Madolumo",
    #|  "default_locale": "en",
    #|  "locales": ["en", "zh-Hans", "ja", "ar"],
    #|  "entries": [
    #|    {
    #|      "key": "app.title",
    #|      "description": "App title",
    #|      "values": {
    #|        "en": "Madolumo",
    #|        "zh-Hans": "马多卢莫",
    #|        "ja": "マドルモ",
    #|        "ar": "مادولومو"
    #|      }
    #|    },
    #|    {
    #|      "key": "auth.welcome_user",
    #|      "description": "Greeting with params",
    #|      "params": [
    #|        { "name": "user_name", "type": "string" },
    #|        { "name": "unread", "type": "int" }
    #|      ],
    #|      "values": {
    #|        "en": "Welcome, {user_name}! You have {unread} unread (100%).",
    #|        "zh-Hans": "欢迎，{user_name}！你有 {unread} 条未读（100%）。",
    #|        "ja": "{user_name}さん、{unread}件の未読（100%）。",
    #|        "ar": "مرحبًا {user_name}! لديك {unread} غير مقروءة (100%)."
    #|      }
    #|    },
    #|    {
    #|      "key": "settings.profile.quote",
    #|      "values": {
    #|        "en": "@help? It's \"ok\" & <good> 100% {{safe}}\nNext",
    #|        "zh-Hans": "@help? '好' & <ok> 100% {{safe}}\n下一行",
    #|        "ja": "@help? \"ok\" & <good> 100% {{safe}}\n次",
    #|        "ar": "@help? \"ok\" & <good> 100% {{safe}}\nالتالي"
    #|      }
    #|    }
    #|  ]
    #|}
  let spec = must_parse_strings(raw)
  assert_true(spec.find_entry("app.title") is Some(_))
  assert_true(spec.find_entry("missing.key") is None)
  let summary = match @i18n.audit_strings(spec) {
    Ok(s) => s
    Err(errs) => fail(errs.join("; "))
  }
  inspect(summary.entry_count, content="3")
  inspect(summary.locale_count, content="4")

  // Apple .lproj
  let lproj = @i18n.emit_apple_lproj(spec)
  inspect(lproj.length(), content="4")
  let en_strings = find_pair(lproj, "en").unwrap()
  assert_true(en_strings.contains("\"app.title\" = \"Madolumo\";"))
  assert_true(
    en_strings.contains(
      "\"auth.welcome_user\" = \"Welcome, {user_name}! You have {unread} unread (100%).\";",
    ),
  )
  assert_true(
    en_strings.contains(
      "\"settings.profile.quote\" = \"@help? It's \\\"ok\\\" & <good> 100% {safe}\\nNext\";",
    ),
  )
  let zh_strings = find_pair(lproj, "zh-Hans").unwrap()
  assert_true(zh_strings.contains("\"app.title\" = \"马多卢莫\";"))

  // Apple .xcstrings
  let xcstrings = @i18n.emit_xcstrings(spec)
  assert_true(xcstrings.contains("\"sourceLanguage\": \"en\""))
  assert_true(xcstrings.contains("\"version\": \"1.0\""))
  assert_true(xcstrings.contains("\"comment\": \"App title\""))

  // Swift L10n
  let swift = @i18n.emit_swift(spec)
  assert_true(swift.contains("enum L10n {"))
  assert_true(swift.contains("typealias MadolumoL10n = L10n"))
  assert_true(swift.contains("enum App {"))
  assert_true(swift.contains("static var title: String"))
  assert_true(
    swift.contains(
      "Bundle.main.localizedString(forKey: \"app.title\", value: \"Madolumo\", table: nil)",
    ),
  )
  assert_true(
    swift.contains(
      "static func welcomeUser(userName: String, unread: Int) -> String",
    ),
  )
  assert_true(
    swift.contains(
      "denguiInterpolate(denguiTemplate, [\"user_name\": userName, \"unread\": String(unread)])",
    ),
  )
  assert_true(swift.contains("private func denguiInterpolate("))

  // Android res/values*
  let android_res = @i18n.emit_android_res(spec)
  inspect(android_res.length(), content="4")
  let default_xml = find_pair(android_res, "values").unwrap()
  assert_true(
    default_xml.contains("<string name=\"app_title\">Madolumo</string>"),
  )
  assert_true(
    default_xml.contains(
      "<string name=\"auth_welcome_user\">Welcome, %1$s! You have %2$d unread (100%%).</string>",
    ),
  )
  assert_true(
    default_xml.contains(
      "<string name=\"settings_profile_quote\">\\@help? It\\'s \\\"ok\\\" &amp; &lt;good&gt; 100% {safe}\\nNext</string>",
    ),
  )
  assert_true(find_pair(android_res, "values-zh-rCN") is Some(_))
  assert_true(find_pair(android_res, "values-ja") is Some(_))
  assert_true(find_pair(android_res, "values-ar") is Some(_))

  // Kotlin L10n
  let kt = @i18n.emit_kotlin(spec, package_name="com.madolumo.mobile.generated")
  assert_true(kt.contains("package com.madolumo.mobile.generated"))
  assert_true(kt.contains("import com.madolumo.mobile.R"))
  assert_true(kt.contains("object L10n {"))
  assert_true(kt.contains("typealias MadolumoL10n = L10n"))
  assert_true(
    kt.contains(
      "fun title(): String =\n      stringResource(R.string.app_title)",
    ),
  )
  assert_true(
    kt.contains(
      "fun title(context: Context): String =\n      context.getString(R.string.app_title)",
    ),
  )
  assert_true(
    kt.contains(
      "fun welcomeUser(userName: String, unread: Int): String =\n      stringResource(R.string.auth_welcome_user, userName, unread)",
    ),
  )
  assert_true(
    kt.contains(
      "fun welcomeUser(context: Context, userName: String, unread: Int): String =\n      context.getString(R.string.auth_welcome_user, userName, unread)",
    ),
  )

  // MoonBit & TypeScript
  let mbt = @i18n.emit_moonbit(spec)
  assert_true(mbt.contains("pub(all) enum MadolumoLocale"))
  assert_true(mbt.contains("pub(all) enum MadolumoI18nKey"))
  assert_true(mbt.contains("pub fn MadolumoI18nKey::lookup"))
  let ts = @i18n.emit_ts(spec)
  assert_true(ts.contains("export type MadolumoLocale ="))
  assert_true(ts.contains("export type MadolumoI18nKey ="))
  assert_true(ts.contains("export function translateMadolumo("))
}

///|
test "audit_strings rejects missing locales, empty translations, invalid/duplicate keys, and placeholder mismatches" {
  // 1. Missing locale translation + empty string
  let missing_raw =
    #|{
    #|  "name": "Bad",
    #|  "default_locale": "en",
    #|  "locales": ["en", "zh-Hans"],
    #|  "entries": [
    #|    {
    #|      "key": "auth.sign_in",
    #|      "values": { "en": "Sign in" }
    #|    },
    #|    {
    #|      "key": "auth.empty",
    #|      "values": { "en": "   ", "zh-Hans": "" }
    #|    }
    #|  ]
    #|}
  let missing_spec = must_parse_strings(missing_raw)
  match @i18n.audit_strings(missing_spec) {
    Ok(_) => fail("expected audit error for missing/empty translations")
    Err(errs) => {
      let joined = errs.join("\n")
      assert_true(joined.contains("missing translation for locale 'zh-Hans'"))
      assert_true(joined.contains("empty translation for locale 'en'"))
      assert_true(joined.contains("empty translation for locale 'zh-Hans'"))
    }
  }

  // 2. Invalid and duplicate keys
  let dup_raw =
    #|{
    #|  "name": "BadKeys",
    #|  "default_locale": "en",
    #|  "locales": ["en"],
    #|  "entries": [
    #|    { "key": "bad..key", "values": { "en": "x" } },
    #|    { "key": "auth.ok", "values": { "en": "Ok" } },
    #|    { "key": "auth.ok", "values": { "en": "Ok 2" } },
    #|    { "key": "a_b.c", "values": { "en": "One" } },
    #|    { "key": "a.b_c", "values": { "en": "Two" } }
    #|  ]
    #|}
  let dup_spec = must_parse_strings(dup_raw)
  match @i18n.audit_strings(dup_spec) {
    Ok(_) => fail("expected audit error for invalid/duplicate/colliding keys")
    Err(errs) => {
      let joined = errs.join("\n")
      assert_true(joined.contains("invalid dot-path key 'bad..key'"))
      assert_true(joined.contains("duplicate entry key 'auth.ok'"))
      assert_true(joined.contains("Android resource ID 'a_b_c'"))
    }
  }

  // 3. Placeholder mismatches across locales
  let mismatch_raw =
    #|{
    #|  "name": "BadParams",
    #|  "default_locale": "en",
    #|  "locales": ["en", "ja"],
    #|  "entries": [
    #|    {
    #|      "key": "auth.greet",
    #|      "params": [{ "name": "name", "type": "string" }],
    #|      "values": {
    #|        "en": "Hello, {name} {extra}",
    #|        "ja": "こんにちは"
    #|      }
    #|    }
    #|  ]
    #|}
  let mismatch_spec = must_parse_strings(mismatch_raw)
  match @i18n.audit_strings(mismatch_spec) {
    Ok(_) => fail("expected audit error for placeholder mismatch")
    Err(errs) => {
      let joined = errs.join("\n")
      assert_true(joined.contains("undeclared placeholder '{extra}'"))
      assert_true(joined.contains("missing placeholder '{name}'"))
    }
  }
}

///|
test "locale_to_android_values_dir maps BCP-47 tags accurately" {
  inspect(@i18n.locale_to_android_values_dir("en", "en"), content="values")
  inspect(
    @i18n.locale_to_android_values_dir("en", "zh-Hans"),
    content="values-zh-rCN",
  )
  inspect(
    @i18n.locale_to_android_values_dir("en", "zh-Hant"),
    content="values-zh-rTW",
  )
  inspect(
    @i18n.locale_to_android_values_dir("en", "zh-Hant-HK"),
    content="values-zh-rHK",
  )
  inspect(@i18n.locale_to_android_values_dir("en", "ja"), content="values-ja")
  inspect(@i18n.locale_to_android_values_dir("en", "ar"), content="values-ar")
  inspect(
    @i18n.locale_to_android_values_dir("en", "pt-BR"),
    content="values-pt-rBR",
  )
  inspect(
    @i18n.locale_to_android_values_dir("en", "es-419"),
    content="values-b+es+419",
  )
  inspect(
    @i18n.locale_to_android_values_dir("en", "sr-Latn-RS"),
    content="values-b+sr+Latn+RS",
  )
}

///|
test "extract_placeholders handles escaped braces and rejects malformed placeholders" {
  let ok1 = match
    @i18n.extract_placeholders("{{raw}} {name} and {count} {{end}}") {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(ok1, ["name", "count"])
  assert_true(@i18n.extract_placeholders("Hello {name") is Err(_))
  assert_true(@i18n.extract_placeholders("Hello name}") is Err(_))
  assert_true(@i18n.extract_placeholders("Hello {}") is Err(_))
  assert_true(@i18n.extract_placeholders("Hello {a{b}}") is Err(_))
  assert_true(@i18n.extract_placeholders("Hello {bad-name}") is Err(_))
}

///|
test "emit_kotlin handles explicit android_package, keyword escaping, and context param collision" {
  let raw =
    #|{
    #|  "name": "Edge",
    #|  "default_locale": "en",
    #|  "locales": ["en"],
    #|  "entries": [
    #|    {
    #|      "key": "in.class",
    #|      "params": [{ "name": "context", "type": "string" }],
    #|      "values": { "en": "?{context}" }
    #|    }
    #|  ]
    #|}
  let spec = must_parse_strings(raw)
  assert_true(@i18n.audit_strings(spec) is Ok(_))
  let kt = @i18n.emit_kotlin(
    spec,
    package_name="com.example.ui",
    android_package="com.example.app",
  )
  assert_true(kt.contains("import com.example.app.R"))
  assert_true(kt.contains("fun `class`(ctx: Context, context: String): String"))
  assert_true(kt.contains("ctx.getString(R.string.in_class, context)"))
  let sw = @i18n.emit_swift(spec)
  assert_true(sw.contains("enum In {"))
  assert_true(sw.contains("static func `class`(context: String) -> String"))
  let res = @i18n.emit_android_res(spec)
  assert_true(find_pair(res, "values").unwrap().contains("\\?%1$s"))
}

///|
test "parse_strings and audit_locales reject invalid schemas cleanly" {
  assert_true(@i18n.parse_strings("not json") is Err(_))
  assert_true(@i18n.parse_strings("[]") is Err(_))
  assert_true(@i18n.parse_strings("{}") is Err(_))
  assert_true(
    @i18n.parse_strings(
      "{\"name\":\"1bad\",\"default_locale\":\"en\",\"locales\":[\"en\"],\"entries\":[]}",
    )
    is Err(_),
  )
  assert_true(
    @i18n.parse_strings(
      "{\"name\":\"Ok\",\"default_locale\":\"\",\"locales\":[\"en\"],\"entries\":[]}",
    )
    is Err(_),
  )
  assert_true(
    @i18n.parse_strings(
      "{\"name\":\"Ok\",\"default_locale\":\"en\",\"locales\":[1],\"entries\":[]}",
    )
    is Err(_),
  )
  assert_true(
    @i18n.parse_strings(
      "{\"name\":\"Ok\",\"default_locale\":\"en\",\"locales\":[\"en\"],\"entries\":[{\"key\":\"a\",\"values\":{\"en\":\"x\"},\"params\":[{\"name\":\"p\",\"type\":\"float\"}]}]}",
    )
    is Err(_),
  )

  let bad_loc_raw =
    #|{
    #|  "name": "BadLoc",
    #|  "default_locale": "fr",
    #|  "locales": ["en", "zh-Hans", "zh-CN", "en", "bad/loc"],
    #|  "entries": [
    #|    { "key": "a.b", "values": { "en": "hi", "zh-Hans": "嗨", "zh-CN": "嗨", "bad/loc": "x", "extra": "y" } }
    #|  ]
    #|}
  let bad_loc_spec = must_parse_strings(bad_loc_raw)
  match @i18n.audit_strings(bad_loc_spec) {
    Ok(_) => fail("expected locale audit errors")
    Err(errs) => {
      let joined = errs.join("\n")
      assert_true(joined.contains("default_locale 'fr' must be included"))
      assert_true(joined.contains("duplicate locale 'en'"))
      assert_true(joined.contains("invalid locale tag 'bad/loc'"))
      assert_true(
        joined.contains("same Android resource directory 'values-zh-rCN'"),
      )
      assert_true(joined.contains("undeclared locale 'extra'"))
    }
  }
}

///|
test "empty entries spec emits valid outputs without unused imports or empty enums" {
  let raw =
    #|{
    #|  "name": "Empty",
    #|  "default_locale": "en",
    #|  "locales": ["en"],
    #|  "entries": []
    #|}
  let spec = must_parse_strings(raw)
  assert_true(@i18n.audit_strings(spec) is Ok(_))
  let kt = @i18n.emit_kotlin(spec)
  assert_true(!kt.contains("import androidx.compose"))
  let mbt = @i18n.emit_moonbit(spec)
  assert_true(mbt.contains("enum EmptyLocale"))
  assert_true(!mbt.contains("EmptyI18nKey"))
  let ts = @i18n.emit_ts(spec)
  assert_true(ts.contains("export type EmptyI18nKey = never;"))
}

///|
test "L10n resolve helpers are emitted for dynamic UiText lookup" {
  let raw =
    #|{
    #|  "name": "Dyn",
    #|  "default_locale": "en",
    #|  "locales": ["en"],
    #|  "entries": [
    #|    { "key": "nav.inbox", "values": { "en": "Messages" } },
    #|    { "key": "chat.unread", "values": { "en": "{count} unread" }, "params": [{ "name": "count", "type": "int" }] }
    #|  ]
    #|}
  let spec = must_parse_strings(raw)
  let swift = @i18n.emit_swift(spec)
  assert_true(
    swift.contains(
      "static func resolve(_ key: String, args: [String: String] = [:]) -> String",
    ),
  )
  let kt = @i18n.emit_kotlin(spec, package_name="com.example.dyn.generated")
  assert_true(
    kt.contains(
      "fun resolve(context: Context, key: String, args: Map<String, String> = emptyMap()): String",
    ),
  )
  assert_true(
    kt.contains("\"nav.inbox\" -> context.getString(R.string.nav_inbox)"),
  )
  assert_true(
    kt.contains(
      "\"chat.unread\" -> context.getString(R.string.chat_unread, (args[\"count\"]?.toIntOrNull() ?: 0))",
    ),
  )
}

///|
test "locale resolution rejects case and generated variant collisions" {
  let spec = must_parse_strings(
    (
      #|{"name":"Cards", "default_locale":"en", "locales":["en","EN","en-AB","en-a-b"], "entries":[]}
    ),
  )
  guard @i18n.audit_strings(spec) is Err(errors) else {
    fail("expected duplicate tags")
  }
  assert_true(errors.join("\n").contains("only by case"))
  assert_true(errors.join("\n").contains("share MoonBit variant 'EnAB'"))
}

///|
test "typed messages and resource formats share the same placeholder boundaries" {
  let spec = must_parse_strings(
    (
      #|{
      #|  "name": "Cards", "default_locale": "en", "locales": ["en", "ja"],
      #|  "entries": [{
      #|    "key": "cards.count",
      #|    "params": [{"name":"type","type":"string"}, {"name":"count","type":"int"}],
      #|    "values": {
      #|      "en":"{{{type}}}: {count} 100% {type}",
      #|      "ja":"{count} {type}@{{ok}}"
      #|    }
      #|  }]
      #|}
    ),
  )
  assert_true(@i18n.audit_strings(spec) is Ok(_))
  let code = @i18n.emit_moonbit(spec)
  assert_true(code.contains("pub fn CardsLocale::resolve(tag : String)"))
  assert_true(
    code.contains(
      "CardsLocale::text_cards_count(self : CardsLocale, arg_type~ : String, count~ : Int32)",
    ),
  )
  assert_true(code.contains("{\\{arg_type}}: \\{count} 100% \\{arg_type}"))
  let xml = @i18n.emit_android_res(spec)
  assert_true(xml[0].1.contains("{%1$s}: %2$d 100%% %1$s"))
  assert_true(xml[1].1.contains("%2$d %1$s@{ok}"))
}

///|
test "generated locale matching respects script, region and explicit overrides" {
  let spec = must_parse_strings(
    (
      #|{"name":"Titles","default_locale":"en","locales":["en","zh-Hans","zh-Hant","zh-HK","zh-SG"],"entries":[]}
    ),
  )
  assert_true(@i18n.audit_strings(spec) is Ok(_))
  let code = @i18n.emit_moonbit(spec)
  assert_true(code.contains("\"zh-cn\" => return ZhHans\n"))
  assert_true(code.contains("\"zh-tw\" => return ZhHant\n"))
  assert_true(code.contains("\"zh-hant-hk\" => return ZhHK\n"))
  assert_true(code.contains("\"zh-sg\" => return ZhSG\n"))
  assert_false(code.contains("\"zh-sg\" => return ZhHans\n"))
  assert_false(code.contains("\"zh-hans-hk\""))
}

///|
test "StringSpec::resolve_locale and format handle fallbacks, escapes, and single-pass args" {
  let spec = must_parse_strings(
    (
      #|{
      #|  "name": "Demo",
      #|  "default_locale": "en",
      #|  "locales": ["en", "ja", "zh-Hans", "zh-HK"],
      #|  "entries": [
      #|    {
      #|      "key": "app.title",
      #|      "values": {
      #|        "en": "Notes",
      #|        "ja": "メモ",
      #|        "zh-Hans": "笔记",
      #|        "zh-HK": "筆記"
      #|      }
      #|    },
      #|    {
      #|      "key": "auth.welcome",
      #|      "params": [
      #|        { "name": "name", "type": "string" },
      #|        { "name": "count", "type": "int" }
      #|      ],
      #|      "values": {
      #|        "en": "{{ok}} {name}: {count} ({name})",
      #|        "ja": "{count} {name}",
      #|        "zh-Hans": "{name} 有 {count} 条",
      #|        "zh-HK": "{name} 有 {count} 條"
      #|      }
      #|    }
      #|  ]
      #|}
    ),
  )
  assert_eq(spec.resolve_locale(""), "en")
  assert_eq(spec.resolve_locale("  JA_jp "), "ja")
  assert_eq(spec.resolve_locale("zh_CN"), "zh-Hans")
  assert_eq(spec.resolve_locale("zh-Hant-HK"), "zh-HK")
  assert_eq(spec.resolve_locale("fr-FR"), "en")
  assert_eq(spec.format("app.title"), Some("Notes"))
  assert_eq(spec.format("app.title", locale="zh_CN"), Some("笔记"))
  assert_eq(
    spec.format("auth.welcome", locale="en", args={
      "name": "{count}",
      "count": "3",
    }),
    Some("{ok} {count}: 3 ({count})"),
  )
  assert_eq(
    spec.format("auth.welcome", locale="ja", args={ "name": "Kai" }),
    Some("{count} Kai"),
  )
  assert_eq(spec.format("missing.key"), None)
}
