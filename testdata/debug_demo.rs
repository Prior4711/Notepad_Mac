fn add(a: i32, b: i32) -> i32 {
    let sum = a + b;
    sum
}

fn main() {
    let x = 2;
    let y = 3;
    let z = add(x, y);
    println!("z={}", z);
}
