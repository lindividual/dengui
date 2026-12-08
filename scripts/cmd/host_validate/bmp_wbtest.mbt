///|
fn test_byte(value : Int32) -> Byte {
  value.to_byte()
}

///|
fn write_u32(bytes : Array[Byte], offset : Int32, value : Int64) -> Unit {
  let encoded = if value < 0L { value + 4294967296L } else { value }
  bytes[offset] = (encoded % 256L).to_int().to_byte()
  bytes[offset + 1] = (encoded / 256L % 256L).to_int().to_byte()
  bytes[offset + 2] = (encoded / 65536L % 256L).to_int().to_byte()
  bytes[offset + 3] = (encoded / 16777216L % 256L).to_int().to_byte()
}

///|
fn tiny_bmp(top_down~ : Bool) -> Bytes {
  let width = 2L
  let height = 2L
  let data_offset = 138L
  let bytes : Array[Byte] = Array::make(154, b'\x00')
  bytes[0] = b'B'
  bytes[1] = b'M'
  write_u32(bytes, 2, data_offset + width * height * 4L)
  write_u32(bytes, 10, data_offset)
  write_u32(bytes, 14, 124L)
  write_u32(bytes, 18, width)
  write_u32(bytes, 22, if top_down { -height } else { height })
  bytes[26] = test_byte(1)
  bytes[28] = test_byte(32)
  write_u32(bytes, 30, 3L)
  write_u32(bytes, 54, 0xff0000L)
  write_u32(bytes, 58, 0xff00L)
  write_u32(bytes, 62, 0xffL)
  write_u32(bytes, 66, 0xff000000L)
  bytes[70] = b'B'
  bytes[71] = b'G'
  bytes[72] = b'R'
  bytes[73] = b's'
  let pixels = [(30, 40, 50), (60, 70, 80), (90, 100, 110), (120, 130, 140)]
  for i, pixel in pixels {
    let (r, g, b) = pixel
    let offset = data_offset.to_int() + i * 4
    bytes[offset] = test_byte(b)
    bytes[offset + 1] = test_byte(g)
    bytes[offset + 2] = test_byte(r)
    bytes[offset + 3] = test_byte(255)
  }
  Bytes::from_array(bytes)
}

///|
test "parse sips rgba bmp top-down pixels" {
  let image = parse_sips32_bmp(tiny_bmp(top_down=true))
  assert_eq(image.width, 2)
  assert_eq(image.height, 2)
  assert_eq(pixel_rgb(image, 0, 0), (30, 40, 50))
  assert_eq(pixel_rgb(image, 1, 0), (60, 70, 80))
  assert_eq(pixel_rgb(image, 0, 1), (90, 100, 110))
}

///|
test "parse sips rgba bmp bottom-up pixels" {
  let image = parse_sips32_bmp(tiny_bmp(top_down=false))
  assert_eq(pixel_rgb(image, 0, 0), (90, 100, 110))
  assert_eq(pixel_rgb(image, 0, 1), (30, 40, 50))
}
