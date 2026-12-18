//! Test crate of rust-ci.yml (ci.yml).

/// Adds two numbers.
#[must_use]
pub const fn add(a: u64, b: u64) -> u64 {
    a + b
}

#[cfg(test)]
mod tests {
    #[test]
    fn adds() {
        assert_eq!(super::add(2, 3), 5);
    }
}
