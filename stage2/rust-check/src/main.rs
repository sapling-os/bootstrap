// SPDX-License-Identifier: GPL-3.0-or-later
fn main() {
    let threads: Vec<_> = (0..4)
        .map(|i| std::thread::spawn(move || i * seven::seven!()))
        .collect();
    let sum: i32 = threads.into_iter().map(|t| t.join().unwrap()).sum();
    std::panic::set_hook(Box::new(|_| {}));
    let caught = std::panic::catch_unwind(|| panic!("x")).is_err();
    println!("{sum} {caught}");
}
