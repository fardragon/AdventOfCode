const std = @import("std");
const common_input = @import("common").input;

const Condition = union(enum) { None: void, Gt: i64, Lt: i64 };
const InstructionKind = union(enum) { Add: i64, Sub: i64 };
const Instruction = struct {
    kind: InstructionKind,
    cond: Condition,

    fn apply(self: @This(), input: i64) i64 {
        switch (self.cond) {
            .Gt => |v| {
                if (input <= v) return input;
            },
            .Lt => |v| {
                if (input >= v) return input;
            },
            .None => {},
        }

        return switch (self.kind) {
            .Add => |v| input + v,
            .Sub => |v| v - input,
        };
    }
};

fn parseProgram(allocator: std.mem.Allocator, input: []const []const u8) !std.ArrayList(Instruction) {
    var instructions: std.ArrayList(Instruction) = .empty;
    try instructions.ensureTotalCapacity(allocator, input.len);

    errdefer instructions.deinit(allocator);

    for (input) |line| {
        var it = std.mem.splitScalar(u8, line, ' ');

        const gt_cond = std.mem.find(u8, line, "if acc >") != null;
        const lt_cond = std.mem.find(u8, line, "if acc <") != null;
        const add_instr = std.mem.startsWith(u8, line, "acc = acc + ");
        const kind = k: {
            if (add_instr) {
                _ = it.next();
                _ = it.next();
                _ = it.next();
                _ = it.next();
                break :k InstructionKind{ .Add = try std.fmt.parseInt(i64, it.next().?, 10) };
            } else {
                _ = it.next();
                _ = it.next();
                const sub = InstructionKind{ .Sub = try std.fmt.parseInt(i64, it.next().?, 10) };
                _ = it.next();
                _ = it.next();
                break :k sub;
            }
        };

        const cond = c: {
            if (gt_cond) {
                _ = it.next();
                _ = it.next();
                _ = it.next();
                break :c Condition{ .Gt = try std.fmt.parseInt(i64, it.next().?, 10) };
            } else if (lt_cond) {
                _ = it.next();
                _ = it.next();
                _ = it.next();
                break :c Condition{ .Lt = try std.fmt.parseInt(i64, it.next().?, 10) };
            } else break :c Condition{ .None = {} };
        };

        instructions.appendAssumeCapacity(Instruction{ .kind = kind, .cond = cond });
    }

    return instructions;
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var instructions = try parseProgram(allocator, input);
    defer instructions.deinit(allocator);

    var accumulator: i64 = 2026;

    for (instructions.items) |inst| {
        // std.debug.print("{d}\n", .{accumulator});
        accumulator = inst.apply(accumulator);
    }

    std.debug.assert(accumulator >= 0);

    return @intCast(accumulator);
}

const Range = struct { left: i64, right: i64 };

fn mergeRanges(ranges: []Range) []Range {
    const lambda = struct {
        pub fn lessThanFn(_: void, a: Range, b: Range) bool {
            if (a.left == b.left) {
                return a.right < b.right;
            } else {
                return a.left < b.left;
            }
        }
    }.lessThanFn;

    std.mem.sort(Range, ranges, {}, lambda);

    var write: usize = 0;
    for (ranges[1..]) |next| {
        const right = ranges[write].right;
        const overlaps_or_touches =
            next.left <= right or
            (right < std.math.maxInt(i64) and next.left == right + 1);

        if (overlaps_or_touches) {
            ranges[write].right = @max(right, next.right);
        } else {
            write += 1;
            ranges[write] = next;
        }
    }

    return ranges[0 .. write + 1];
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var instructions = try parseProgram(allocator, input);
    defer instructions.deinit(allocator);

    var current_ranges: std.ArrayList(Range) = .empty;
    defer current_ranges.deinit(allocator);

    try current_ranges.append(allocator, Range{ .left = 2026, .right = 2026 });

    var next_ranges: std.ArrayList(Range) = .empty;
    defer next_ranges.deinit(allocator);

    for (0..instructions.items.len) |inst_ix| {
        const inst = instructions.items[instructions.items.len - 1 - inst_ix];
        next_ranges.clearRetainingCapacity();

        for (current_ranges.items) |current_range| {
            const next_range = switch (inst.kind) {
                .Add => |v| Range{ .left = current_range.left - v, .right = current_range.right - v },
                .Sub => |v| Range{ .left = v - current_range.right, .right = v - current_range.left },
            };

            switch (inst.cond) {
                .None => try next_ranges.append(allocator, next_range),
                .Lt => |v| {
                    if (next_range.left < v) {
                        try next_ranges.append(allocator, Range{
                            .left = next_range.left,
                            .right = @min(v - 1, next_range.right),
                        });
                    }
                    if (current_range.right >= v) {
                        try next_ranges.append(allocator, Range{
                            .left = @max(current_range.left, v),
                            .right = current_range.right,
                        });
                    }
                },
                .Gt => |v| {
                    if (next_range.right > v) {
                        try next_ranges.append(allocator, Range{
                            .left = @max(v + 1, next_range.left),
                            .right = next_range.right,
                        });
                    }
                    if (current_range.left <= v) {
                        try next_ranges.append(allocator, Range{
                            .left = current_range.left,
                            .right = @min(v, current_range.right),
                        });
                    }
                },
            }
        }

        const merged = mergeRanges(next_ranges.items);

        current_ranges.clearRetainingCapacity();
        try current_ranges.appendSlice(allocator, merged);
    }

    // std.debug.print("Found {d} ranges\n", .{current_ranges.items.len});

    var score: u64 = 0;

    for (current_ranges.items) |range| {
        // std.debug.print("{d} - {d}\n", .{ range.left, range.right });
        std.debug.assert(range.right >= range.left);
        score += @intCast((range.right - range.left + 1));
    }

    return score;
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
        "acc = acc + 48 if acc < 460",
        "acc = 1538 - acc",
        "acc = 2109 - acc if acc > 1055",
        "acc = acc + 513",
        "acc = acc + -8 if acc > 1554",
        "acc = 3937 - acc",
        "acc = 4773 - acc if acc > 2385",
        "acc = acc + 1 if acc > 2380",
        "acc = 4765 - acc if acc < 2382",
        "acc = acc + -1 if acc < 2384",
        "acc = 4769 - acc if acc < 2385",
        "acc = acc + -359",
    };

    try std.testing.expectEqual(@as(u64, 3545), try solvePart1(allocator, &test_input));
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "acc = acc + 48 if acc < 460",
        "acc = 1538 - acc",
        "acc = 2109 - acc if acc > 1055",
        "acc = acc + 513",
        "acc = acc + -8 if acc > 1554",
        "acc = 3937 - acc",
        "acc = 4773 - acc if acc > 2385",
        "acc = acc + 1 if acc > 2380",
        "acc = 4765 - acc if acc < 2382",
        "acc = acc + -1 if acc < 2384",
        "acc = 4769 - acc if acc < 2385",
        "acc = acc + -359",
    };

    try std.testing.expectEqual(@as(u64, 40), try solvePart2(allocator, &test_input));
}
