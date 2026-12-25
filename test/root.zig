//! The generated tests: the package through its public API, on input made
//! from the test seed, which `just fuzz` varies.

test {
    _ = @import("props.zig");
    _ = @import("adapters.zig");
    _ = @import("detector.zig");
    _ = @import("labels.zig");
}
