const std = @import("std");
const common_input = @import("common").input;

const Input = struct {
    seed: []const u8,
    start: usize,
    length: usize,
};

fn parseInput(allocator: std.mem.Allocator, input: []const []const u8) !Input {
    _ = allocator; // autofix

    if (input.len != 3) return error.InvalidInput;

    var seed_it = std.mem.splitSequence(u8, input[0], ": ");
    var start_it = std.mem.splitSequence(u8, input[1], ": ");
    var length_it = std.mem.splitSequence(u8, input[2], ": ");

    _ = seed_it.next();
    _ = start_it.next();
    _ = length_it.next();

    return .{
        .seed = seed_it.next().?,
        .start = try std.fmt.parseInt(usize, start_it.next().?, 10),
        .length = try std.fmt.parseInt(usize, length_it.next().?, 10),
    };
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) ![]const u8 {
    const data = try parseInput(allocator, input);

    var password: std.ArrayList(u8) = .empty;
    defer password.deinit(allocator);

    try password.appendSlice(allocator, data.seed);

    var step: usize = 1;
    while (password.items.len < data.start + data.length) : (step += 1) {
        const append = password.items[step - 1 ..][0..step];
        var it = std.mem.reverseIterator(append);

        try password.ensureUnusedCapacity(allocator, append.len);
        while (it.next()) |c| {
            password.appendAssumeCapacity(c);
        }

        // std.debug.print("Step {d}:\n{s}\n", .{ step, password.items });
    }

    return try allocator.dupe(u8, password.items[data.start - 1 ..][0..data.length]);
}

fn go_back(input: Input, index: usize) struct { usize, usize } {
    if (index < input.seed.len) {
        return .{ 0, index };
    }

    const delta = index - input.seed.len;
    const steps: usize = @intFromFloat(@divFloor((@sqrt(@as(f64, @floatFromInt(8 * delta + 1))) - 1), 2));
    const new_index = index - input.seed.len - (steps * (steps + 1) / 2);
    return .{ steps + 1, new_index };
}

fn get_pass_character_at_ix(input: Input, index: usize) u8 {
    var steps, var tmp_index = go_back(input, index);

    while (steps > 0) {
        const prev_ix = 2 * steps - 2 - tmp_index;
        const new_steps, const new_index = go_back(input, prev_ix);
        steps = new_steps;
        tmp_index = new_index;
    }

    return input.seed[tmp_index];
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) ![]const u8 {
    const data = try parseInput(allocator, input);

    var password: std.ArrayList(u8) = .empty;
    defer password.deinit(allocator);

    try password.ensureTotalCapacity(allocator, data.length);

    const offset = 100_000_000_000_000;

    for (data.start - 1 + offset..data.start - 1 + data.length + offset) |ix| {
        password.appendAssumeCapacity(get_pass_character_at_ix(data, ix));
    }

    return try allocator.dupe(u8, password.items);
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

    const part_1 = try solvePart1(allocator, input.items);
    defer allocator.free(part_1);
    std.debug.print("Part 1 solution: {s}\n", .{part_1});
    const part_2 = try solvePart2(allocator, input.items);
    defer allocator.free(part_2);
    std.debug.print("Part 2 solution: {s}\n", .{part_2});
}

test "solve part 1 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "Seed: abcde",
        "Password start: 60",
        "Password length: 8",
    };

    const solution = try solvePart1(allocator, &test_input);
    defer allocator.free(solution);

    try std.testing.expectEqualStrings("dceacbed", solution);
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "Seed: abcde",
        "Password start: 60",
        "Password length: 8",
    };

    const solution = try solvePart2(allocator, &test_input);
    defer allocator.free(solution);

    try std.testing.expectEqualStrings("edebcaac", solution);
}
