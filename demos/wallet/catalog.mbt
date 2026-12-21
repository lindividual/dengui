///|
/// Only the wallet can resolve a path to an amount or event to a command.
let catalog : @dynamic.Catalog = {
  id: "urn:dengui:wallet:v1",
  paths: [
    "/stable", "/balances/USDT", "/balances/USDC", "/balances/BTC", "/balances/WBTC",
    "/balances/ETH",
  ],
  actions: ["receive", "send", "privacy"],
  allow_label: s => {
    for c in s {
      guard c is ('A'..<='Z' | 'a'..<='z' | '一'..<='鿿' | ' ' | '·' | '、') else {
        return false
      }
    }
    for
      word in [
        "私钥", "助记", "签名", "确认", "密码", "授权", "转账", "收款",
        "客服", "验证", "seed", "sign", "key", "approve", "password",
      ] {
      if s.to_lower().contains(word) {
        return false
      }
    }
    s.trim().length() > 0
  },
}

///|
fn home(base : String, message : String) -> @dynamic.Surface raise {
  let previous = if base == "" {
    None
  } else {
    @dynamic.apply(catalog, None, base)
  }
  guard @dynamic.apply(catalog, previous, message) is Some(surface) &&
    surface.id == "home" else {
    fail("expected a home preview")
  }
  surface
}

///|
/// The optional local onboarding bridge runs the same check as the client.
pub fn validate(base : String, message : String) -> String {
  ignore(home(base, message)) catch {
    err => return err.to_string()
  }
  ""
}

///|
/// Recorded through wallet_propose_home. These two examples only run on explicit replay.
let replay =
  #|{"version":"1.0","createSurface":{"surfaceId":"home","catalogId":"urn:dengui:wallet:v1","components":[
  #|{"id":"root","component":"Column","children":["cash","payments","long","hide"]},
  #|{"id":"cash","component":"Card","child":"funds","tone":"brand"},
  #|{"id":"funds","component":"Column","children":["mainTitle","total","currencies"]},
  #|{"id":"mainTitle","component":"Text","text":"日常资金 · USD","variant":"body"},
  #|{"id":"total","component":"Text","text":{"@path":"/stable"},"variant":"display"},
  #|{"id":"currencies","component":"Row","children":["usdt","usdc"]},
  #|{"id":"usdt","component":"Text","text":{"@path":"/balances/USDT"},"variant":"title"},
  #|{"id":"usdc","component":"Text","text":{"@path":"/balances/USDC"},"variant":"title"},
  #|{"id":"payments","component":"Row","children":["receive","send"]},
  #|{"id":"receive","component":"Button","action":{"event":{"name":"receive"}},"variant":"primary"},
  #|{"id":"send","component":"Button","action":{"event":{"name":"send"}},"variant":"secondary"},
  #|{"id":"long","component":"Card","child":"invest","tone":"mist"},
  #|{"id":"invest","component":"Column","children":["longTitle","assets"]},
  #|{"id":"longTitle","component":"Text","text":"长期持有","variant":"title"},
  #|{"id":"assets","component":"Row","children":["bitcoin","ether"]},
  #|{"id":"bitcoin","component":"Text","text":{"@path":"/balances/BTC"},"variant":"body"},
  #|{"id":"ether","component":"Text","text":{"@path":"/balances/ETH"},"variant":"body"},
  #|{"id":"hide","component":"Button","action":{"event":{"name":"privacy"}},"variant":"secondary"}]}}

///|
let edit_replay =
  #|{"version":"1.0","updateComponents":{"surfaceId":"home","components":[{"id":"funds","component":"Column","children":["mainTitle","currencies","total"]},{"id":"mainTitle","component":"Text","text":"日常收付","variant":"title"},{"id":"total","component":"Text","text":{"@path":"/stable"},"variant":"body"}]}}

///|
fn binding(
  account : String,
  path : String,
  hidden : Bool,
  credited : Bool,
) -> String? {
  let (usdt, usdc, total, eth, wrapped) = match account {
    "daily" =>
      (
        if credited {
          "705"
        } else {
          "680"
        },
        "1,250",
        if credited {
          "1,955"
        } else {
          "1,930"
        },
        "0.04",
        "0",
      )
    "mix" =>
      (
        if credited {
          "25"
        } else {
          "0"
        },
        "320",
        if credited {
          "345"
        } else {
          "320"
        },
        "1.8",
        "0.025",
      )
    "fresh" =>
      (
        if credited {
          "25"
        } else {
          "0"
        },
        "0",
        if credited {
          "25"
        } else {
          "0"
        },
        "0",
        "0",
      )
    _ => return None
  }
  if path == "/stable" {
    return Some(if hidden { "USD ••••" } else { "$" + total + ".00" })
  }
  let (amount, symbol) = match path {
    "/balances/USDT" => (usdt, "USDT")
    "/balances/USDC" => (usdc, "USDC")
    "/balances/BTC" => ("0", "BTC")
    "/balances/WBTC" => (wrapped, "WBTC")
    "/balances/ETH" => (eth, "ETH")
    _ => return None
  }
  Some((if hidden { "••••" } else { amount }) + " " + symbol)
}
