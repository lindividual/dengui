///|
let first : ReadOnlyArray[String] = [
  "Aria", "Leo", "Emma", "Luca", "Bea", "Noah", "Ada", "Finn", "Vera", "Eli", "Anne",
  "Noel", "Mila", "Sam", "Rosa", "Tom",
]

///|
let last : ReadOnlyArray[String] = [
  "Klein", "Huang", "Kim", "Moore", "Lopez", "Roy", "Costa", "Singh", "Okada", "Patel",
  "Tran", "Lin", "Bell",
]

///|
let notes : ReadOnlyArray[String] = [
  "The monthly report is ready for review and includes every region in the sales summary.",
  "Can we check the figures for the new stores together before Thursday's planning meeting?",
  "The missing order just arrived.", "We traced the unexpected refunds to a discount that applied twice during the holiday sale.",
  "Tuesday works for me.", "The distribution team asked for a later start so everyone can join the weekly review.",
  "Our busiest location just switched to the updated checkout and the morning queue is much shorter.",
  "Please verify the city.", "The first shipment has cleared customs and should reach the warehouse early next week.",
  "Call if you need another copy.", "The first results are in and the shorter sign up form appears to make a difference for new users.",
  "Great result this month!",
]

///|
fn digits(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    n.to_string()
  }
}

///|
fn metrics(tick : Int32) -> Json {
  if tick == 0 {
    return ["$84,254", "2,431", "3.28%", "$94.12"]
  }
  let step = fn(i) { (tick * 37 + i * 11) % 97 }
  let total = 84000 + step(0) * 13
  let tail = total % 1000
  let amount = (total / 1000).to_string() +
    "," +
    (if tail < 100 { "0" } else { "" }) +
    digits(tail)
  Json([
    "$\{amount}",
    "2,\{400 + step(1)}",
    "3.\{digits(step(2))}%",
    "$\{90 + step(3) % 9}.\{digits(step(3))}",
  ])
}

///|
fn chart(input : (Int32, Bool)) -> Json {
  let (period, compare) = input
  let wave = [0, 22, 48, 70, 88, 96, 90, 74, 52, 30, 12, 4]
  let height = fn(i) {
    40 + wave[(i + period * 3) % 12] + (i * 37 + period * 53) % 41 + 20 * period
  }
  Json(
    Array::makei(24, i => {
      let prior = if compare { (height((i + 5) % 24) * 4 + 2) / 5 } else { 0 }
      [height(i), prior]
    }),
  )
}

///|
fn message(i : Int32) -> Json {
  let author = first[(3 * i + 1) % 16] + " " + last[(7 * i + 2) % 13]
  let time = digits(8 + i / 6 % 10) + ":" + digits(i * 7 % 60)
  let body = Array::makei(1 + i % 3, k => notes[(5 * i + 7 * k) % 12]).join(" ")
  Json([author, time, body])
}

///|
fn customer(i : Int32) -> String {
  first[i * 7 % 16] + " " + last[(i * 5 + i / 3) % 13]
}

///|
fn status(i : Int32) -> Int32 {
  match i % 4 {
    1 => 3
    3 => 1
    other => other
  }
}

///|
fn catalog(n : Int32) -> Json {
  Json(
    Array::makei(n, i => {
      (customer(i), status(i), i * 37 % 101, @orders.cents(i))
    }),
  )
}

///|
fn visible(input : (Int32, Int32, String, Bool)) -> Json {
  let (n, mask, search, sorted) = input
  let ids : Array[Int32] = []
  for i in 0..<n {
    if (mask & (1 << status(i))) != 0 &&
      (search.is_empty() || customer(i).to_lower().contains(search)) {
      ids.push(i)
    }
  }
  if sorted {
    ids.sort_by((a, b) => {
      let diff = @orders.cents(b) - @orders.cents(a)
      if diff == 0 {
        a.compare(b)
      } else {
        diff
      }
    })
  }
  Json(ids)
}
