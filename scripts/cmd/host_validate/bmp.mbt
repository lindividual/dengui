///|
priv struct BmpImage {
  bytes : Bytes
  width : Int32
  height : Int32
  data_offset : Int32
  top_down : Bool
}

///|
fn byte_at(bytes : Bytes, offset : Int32) -> Int32 {
  bytes[offset].to_int()
}

///|
fn u32le(bytes : Bytes, offset : Int32) -> Int64 {
  byte_at(bytes, offset).to_int64() +
  byte_at(bytes, offset + 1).to_int64() * 256L +
  byte_at(bytes, offset + 2).to_int64() * 65536L +
  byte_at(bytes, offset + 3).to_int64() * 16777216L
}

///|
fn i32le(bytes : Bytes, offset : Int32) -> Int32 {
  let unsigned = u32le(bytes, offset)
  let signed = if unsigned >= 2147483648L {
    unsigned - 4294967296L
  } else {
    unsigned
  }
  signed.to_int()
}

///|
fn expect_bytes(
  bytes : Bytes,
  offset : Int32,
  expected : Array[Int32],
  label : String,
) -> Unit raise {
  for i, value in expected {
    @lib.require(
      byte_at(bytes, offset + i) == value,
      "unexpected BMP \{label} at byte \{offset + i}",
    )
  }
}

///|
fn parse_sips32_bmp(bytes : Bytes) -> BmpImage raise {
  @lib.require(bytes.length() >= 138, "BMP capture is too small")
  @lib.require(byte_at(bytes, 0) == 66, "BMP capture missing B signature")
  @lib.require(byte_at(bytes, 1) == 77, "BMP capture missing M signature")
  let data_offset = u32le(bytes, 10).to_int()
  let dib_size = u32le(bytes, 14).to_int()
  @lib.require(dib_size >= 108, "BMP capture lacks bitfield masks")
  let width = i32le(bytes, 18)
  let signed_height = i32le(bytes, 22)
  let top_down = signed_height < 0
  let height = if top_down { -signed_height } else { signed_height }
  @lib.require(width > 0 && height > 0, "BMP capture has empty dimensions")
  @lib.require(
    byte_at(bytes, 26) == 1 && byte_at(bytes, 27) == 0,
    "BMP planes must be 1",
  )
  @lib.require(
    byte_at(bytes, 28) == 32 && byte_at(bytes, 29) == 0,
    "BMP capture must be 32-bit",
  )
  @lib.require(u32le(bytes, 30) == 3L, "BMP capture must use bitfields")
  expect_bytes(bytes, 54, [0, 0, 255, 0], "red mask")
  expect_bytes(bytes, 58, [0, 255, 0, 0], "green mask")
  expect_bytes(bytes, 62, [255, 0, 0, 0], "blue mask")
  expect_bytes(bytes, 66, [0, 0, 0, 255], "alpha mask")
  let needed = data_offset.to_int64() +
    width.to_int64() * height.to_int64() * 4L
  @lib.require(
    bytes.length().to_int64() >= needed,
    "BMP capture is truncated: length=\{bytes.length()} needed=\{needed}",
  )
  { bytes, width, height, data_offset, top_down, }
}

///|
fn pixel_rgb(
  image : BmpImage,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32) raise {
  @lib.require(
    x >= 0 && x < image.width && y >= 0 && y < image.height,
    "pixel sample out of bounds: x=\{x} y=\{y} width=\{image.width} height=\{image.height}",
  )
  let row = if image.top_down { y } else { image.height - 1 - y }
  let offset = image.data_offset + row * image.width * 4 + x * 4
  (
    byte_at(image.bytes, offset + 2),
    byte_at(image.bytes, offset + 1),
    byte_at(image.bytes, offset),
  )
}
