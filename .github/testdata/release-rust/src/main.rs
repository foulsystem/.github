//! Test binary of release-rust.yml (ci.yml).

fn main() {
    println!("release-test {}", env!("CARGO_PKG_VERSION"));
}
