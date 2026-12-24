///|
#external
priv type BrowserValue

///|
extern "js" fn js_null() -> BrowserValue =
  #|() => null

///|
extern "js" fn js_string(value : String) -> BrowserValue =
  #|s => s

///|
extern "js" fn js_number(value : Double) -> BrowserValue =
  #|n => n === 0 ? 0 : n

///|
extern "js" fn js_bool(value : Bool) -> BrowserValue =
  #|b => !!b

///|
extern "js" fn js_array(items : FixedArray[BrowserValue]) -> BrowserValue =
  #|items => items

///|
extern "js" fn js_object() -> BrowserValue =
  #|() => ({})

///|
extern "js" fn set_field(
  obj : BrowserValue,
  key : String,
  value : BrowserValue,
) -> Unit =
  #|(obj,key,value) => {
  #|  if (key === '__proto__') {
  #|    Object.defineProperty(obj,key,{value,writable:true,enumerable:true,configurable:true});
  #|  } else obj[key] = value;
  #|}

///|
extern "js" fn js_parse(text : String) -> BrowserValue =
  #|text => JSON.parse(text)

///|
fn browser_copy(json : Json, depth : Int32) -> BrowserValue {
  if depth == 64 {
    return js_parse(json.stringify())
  }
  match json {
    Null => js_null()
    True => js_bool(true)
    False => js_bool(false)
    String(s) => js_string(s)
    Number(n, repr=None) if n.is_finite() => js_number(n)
    Number(_, ..) => js_parse(json.stringify())
    Array(items) =>
      js_array(
        FixedArray::makei(items.length(), i => browser_copy(items[i], depth + 1)),
      )
    Object(fields) => {
      let obj = js_object()
      for k, value in fields {
        set_field(obj, k, browser_copy(value, depth + 1))
      }
      obj
    }
  }
}

///|
fn read_rows(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> BrowserValue {
  browser_copy(@bridge.read_rows_value(key, offset, limit, generation), 0)
}
