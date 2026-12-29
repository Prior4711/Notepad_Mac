fn add(a: i32, b: i32) -> i32 {
    let sum = a + b;
    sum
}

fn main() {
    let x = 5;
    let y = add(x, 37);
    println!("Ergebnis: {}", y);
}
