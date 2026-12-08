///|
/// Distinct-key permutation derived from random weights: positions are
/// stably sorted by weight, so the result is always a permutation of
/// `0..<n` with no duplicate keys, and quickcheck can shrink the weights.
fn weights_to_permutation(weights : Array[Int32]) -> Array[Int32] {
  let order = Array::makei(weights.length(), fn(i) { i })
  order.sort_by(fn(a, b) {
    let by_weight = weights[a].compare(weights[b])
    if by_weight != 0 {
      by_weight
    } else {
      a.compare(b)
    }
  })
  order
}

///|
fn order_text(order : Array[Int32]) -> String {
  "[" + order.map(fn(i) { i.to_string() }).join(",") + "]"
}

///|
test "quickcheck: any keyed permutation reorders with zero creates and removes" {
  @quickcheck.check(
    (pairs : Array[(Int32, Int32)]) => {
      let initial = weights_to_permutation(pairs.map(fn(p) { p.0 }))
      let desired = weights_to_permutation(pairs.map(fn(p) { p.1 }))
      let (order, _moves, creates, removes) = reorder_outcome(initial, desired)
      order == desired && creates == 0 && removes == 0
    },
    counterexample_context=pairs => {
      let initial = weights_to_permutation(pairs.map(fn(p) { p.0 }))
      let desired = weights_to_permutation(pairs.map(fn(p) { p.1 }))
      let (order, moves, creates, removes) = reorder_outcome(initial, desired)
      "initial=\{order_text(initial)} desired=\{order_text(desired)} final=\{order_text(order)} moves=\{moves} creates=\{creates} removes=\{removes}"
    },
    count=500,
    max_size=32,
    seed=2026,
  )
}

///|
test "weights_to_permutation yields distinct keys" {
  let perm = weights_to_permutation([5, -1, 5, 0])
  assert_eq(perm, [1, 3, 0, 2])
}
