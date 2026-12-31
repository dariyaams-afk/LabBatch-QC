///|
test "algebraic root enclosure handles exact midpoints and signed vertices" {
  let band = Band::{ a: int_of(1), b: int_of(-2), disc: int_of(1), }
  assert_eq(band.outer_float(int_of(1), true), 1.0)
  assert_eq(band.outer_float(int_of(1), false), 3.0)
  assert_true(band.outside(int_of(1), int_of(1), true))
  assert_false(band.outside(int_of(1), int_of(1), false))
  assert_false(band.outside(int_of(3), int_of(1), true))
  assert_true(band.outside(int_of(3), int_of(1), false))
  assert_false(band.outside(int_of(2), int_of(1), true))
  assert_false(band.outside(int_of(2), int_of(1), false))
  assert_eq(band.outer_float(int_of(1) << 1074, true), 5.0e-324)
  assert_eq(
    band.outer_float(int_of(1) << 1074, false).reinterpret_as_uint64(),
    3UL,
  )
}
