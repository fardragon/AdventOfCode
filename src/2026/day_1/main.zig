const std = @import("std");
const common_input = @import("common").input;

fn parseIds(allocator: std.mem.Allocator, input: []const []const u8) !std.ArrayList(u16) {
    var ids: std.ArrayList(u16) = .empty;
    try ids.ensureTotalCapacity(allocator, input.len);

    errdefer ids.deinit(allocator);

    for (input) |line| {
        const id = try std.fmt.parseInt(u16, line, 10);
        ids.appendAssumeCapacity(id);
    }

    return ids;
}

fn solve(allocator: std.mem.Allocator, input: []const []const u8, sort_func: fn (usize, usize) bool) !u64 {
    var ids = try parseIds(allocator, input);
    defer ids.deinit(allocator);

    var counts: std.array_hash_map.Auto(u16, usize) = .empty;
    defer counts.deinit(allocator);

    for (ids.items) |id| {
        const entry = try counts.getOrPut(allocator, id);
        if (entry.found_existing) {
            entry.value_ptr.* += 1;
        } else {
            entry.value_ptr.* = 1;
        }
    }

    const SortCtx = struct {
        func: *const fn (usize, usize) bool,
        counts: []usize,

        pub fn lessThan(ctx: @This(), a_index: usize, b_index: usize) bool {
            return ctx.func(ctx.counts[a_index], ctx.counts[b_index]);
        }
    };

    counts.sortUnstable(SortCtx{ .func = sort_func, .counts = counts.values() });

    std.debug.assert(counts.count() >= 3);
    const vec: @Vector(3, u64) = counts.keys()[counts.count() - 3 ..][0..3].*;
    return @reduce(.Mul, vec);
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    const sort_func = struct {
        pub fn func(a: usize, b: usize) bool {
            return a < b;
        }
    }.func;

    return solve(allocator, input, sort_func);
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    const sort_func = struct {
        pub fn func(a: usize, b: usize) bool {
            return a >= b;
        }
    }.func;

    return solve(allocator, input, sort_func);
}

pub fn main(init: std.process.Init) !void {
    var allocator = init.gpa;

    var input = try common_input.readFileInput(allocator, init.io, "input.txt");
    defer {
        for (input.items) |item| {
            allocator.free(item);
        }
        input.deinit(allocator);
    }

    std.debug.print("Part 1 solution: {d}\n", .{try solvePart1(allocator, input.items)});
    std.debug.print("Part 2 solution: {d}\n", .{try solvePart2(allocator, input.items)});
}

test "solve part 1 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "57",
        "57",
        "55",
        "57",
        "76",
        "78",
        "57",
        "45",
        "43",
        "78",
        "43",
        "76",
        "43",
        "78",
        "57",
        "45",
        "57",
        "76",
        "43",
        "43",
        "76",
    };

    const result = try solvePart1(allocator, &test_input);

    try std.testing.expectEqual(@as(u64, 186276), result);
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "57",
        "57",
        "55",
        "57",
        "76",
        "78",
        "57",
        "45",
        "43",
        "78",
        "43",
        "76",
        "43",
        "78",
        "57",
        "45",
        "57",
        "76",
        "43",
        "43",
        "76",
    };

    const result = try solvePart2(allocator, &test_input);

    try std.testing.expectEqual(@as(u64, 193050), result);
}
