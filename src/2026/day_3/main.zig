const std = @import("std");
const common_input = @import("common").input;

const Forest = @import("common").grid.Grid(bool);

fn parseForest(allocator: std.mem.Allocator, input: []const []const u8) !Forest {
    const width = input[0].len;
    const height = input.len;

    var fields: std.ArrayList(bool) = .empty;
    errdefer fields.deinit(allocator);

    try fields.ensureTotalCapacity(allocator, width * height);

    for (input) |line| {
        if (line.len != width) return error.InvalidInput;

        for (line) |c| {
            switch (c) {
                '.' => fields.appendAssumeCapacity(false),
                '#' => fields.appendAssumeCapacity(true),
                else => return error.InvalidInput,
            }
        }
    }

    return Forest{
        .data = fields,
        .width = width,
        .height = height,
    };
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var forest = try parseForest(allocator, input);
    defer forest.data.deinit(allocator);

    var square_count: u64 = 0;

    for (0..forest.width - 1) |sx| {
        for (0..forest.height - 1) |sy| {
            const max_square_size = @min(forest.width - sx, forest.height - sy);

            for (1..max_square_size + 1) |size| {
                const a = forest.get(@intCast(sx), @intCast(sy)) orelse false;
                const b = forest.get(@intCast(sx + size), @intCast(sy)) orelse false;
                const c = forest.get(@intCast(sx), @intCast(sy + size)) orelse false;
                const d = forest.get(@intCast(sx + size), @intCast(sy + size)) orelse false;
                if (a and b and c and d) {
                    square_count += 1;
                    // std.debug.print("Found square at ({}, {}) with size {}\n", .{ sx, sy, size });
                }
            }
        }
    }

    return square_count;
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var forest = try parseForest(allocator, input);
    defer forest.data.deinit(allocator);

    var square_count: u64 = 0;

    for (0..forest.len()) |ai| {
        const ax = try forest.mapToX(@intCast(ai));
        const ay = try forest.mapToY(@intCast(ai));

        if (!(forest.get(ax, ay) orelse false)) continue;

        for (0..forest.len()) |bi| {
            if (ai == bi) continue;

            const bx = try forest.mapToX(@intCast(bi));
            const by = try forest.mapToY(@intCast(bi));

            if (!(forest.get(bx, by) orelse false)) continue;
            if (bx < ax or by <= ay) continue;

            const cx = bx - by + ay;
            const cy = by + bx - ax;

            const dx = ax - by + ay;
            const dy = ay + bx - ax;

            const c = forest.get(cx, cy) orelse false;
            const d = forest.get(dx, dy) orelse false;

            if (c and d) {
                square_count += 1;
                // std.debug.print(
                //     "Found square with corners ({}, {}), ({}, {}), ({}, {}), ({}, {})\n",
                //     .{
                //         ax,
                //         ay,
                //         bx,
                //         by,
                //         bx - by + ay,
                //         by + bx - ax,
                //         ax - by + ay,
                //         ay + bx - ax,
                //     },
                // );
            }
        }
    }

    return square_count;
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
    const test_input_1_1 = [_][]const u8{
        "#...#",
        ".....",
        ".....",
        ".....",
        "#...#",
    };

    const test_input_1_2 = [_][]const u8{
        ".#..#",
        ".....",
        ".....",
        ".#..#",
        ".....",
    };

    const test_input_1_3 = [_][]const u8{
        ".....",
        ".....",
        ".##..",
        ".##..",
        ".....",
    };

    const test_input_1_4 = [_][]const u8{
        "#.###",
        ".##.#",
        "##.##",
        ".#.#.",
        ".##.#",
    };

    try std.testing.expectEqual(@as(u64, 1), try solvePart1(allocator, &test_input_1_1));
    try std.testing.expectEqual(@as(u64, 1), try solvePart1(allocator, &test_input_1_2));
    try std.testing.expectEqual(@as(u64, 1), try solvePart1(allocator, &test_input_1_3));
    try std.testing.expectEqual(@as(u64, 1), try solvePart1(allocator, &test_input_1_4));

    const test_input_2_1 = [_][]const u8{
        "#..#",
        ".##.",
        ".##.",
        "#..#",
    };

    const test_input_2_2 = [_][]const u8{
        "#...#",
        ".....",
        "..#.#",
        ".....",
        "#.#.#",
    };

    const test_input_2_3 = [_][]const u8{
        "#...#..",
        ".......",
        "..#...#",
        ".......",
        "#...#..",
        ".......",
        "..#...#",
    };

    const test_input_2_4 = [_][]const u8{
        ".##..",
        ".##.#",
        ".....",
        "#.##.",
        "..##.",
    };

    try std.testing.expectEqual(@as(u64, 2), try solvePart1(allocator, &test_input_2_1));
    try std.testing.expectEqual(@as(u64, 2), try solvePart1(allocator, &test_input_2_2));
    try std.testing.expectEqual(@as(u64, 2), try solvePart1(allocator, &test_input_2_3));
    try std.testing.expectEqual(@as(u64, 2), try solvePart1(allocator, &test_input_2_4));

    const test_input_5_1 = [_][]const u8{
        "#.#.#",
        ".....",
        "#.#.#",
        ".....",
        "#.#.#",
    };

    try std.testing.expectEqual(@as(u64, 5), try solvePart1(allocator, &test_input_5_1));

    const test_input_30_1 = [_][]const u8{
        "#####",
        "#####",
        "#####",
        "#####",
        "#####",
    };

    try std.testing.expectEqual(@as(u64, 30), try solvePart1(allocator, &test_input_30_1));
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;

    const test_input_1_1 = [_][]const u8{
        "#...#",
        ".....",
        ".....",
        ".....",
        "#...#",
    };

    const test_input_1_2 = [_][]const u8{
        ".#...",
        "....#",
        ".....",
        "#....",
        "...#.",
    };

    const test_input_1_3 = [_][]const u8{
        "..#..",
        ".....",
        "#...#",
        ".....",
        "..#..",
    };

    const test_input_1_4 = [_][]const u8{
        "....#..",
        ".......",
        "#......",
        ".......",
        "......#",
        ".......",
        "..#....",
    };

    try std.testing.expectEqual(@as(u64, 1), try solvePart2(allocator, &test_input_1_1));
    try std.testing.expectEqual(@as(u64, 1), try solvePart2(allocator, &test_input_1_2));
    try std.testing.expectEqual(@as(u64, 1), try solvePart2(allocator, &test_input_1_3));
    try std.testing.expectEqual(@as(u64, 1), try solvePart2(allocator, &test_input_1_4));

    const test_input_5_1 = [_][]const u8{
        "#.###",
        ".##.#",
        "##.##",
        ".#.#.",
        ".##.#",
    };
    try std.testing.expectEqual(@as(u64, 5), try solvePart2(allocator, &test_input_5_1));

    const test_input_6_1 = [_][]const u8{
        "#..#..#",
        ".......",
        ".......",
        "#..#..#",
        ".......",
        ".......",
        "#..#..#",
    };

    const test_input_6_2 = [_][]const u8{
        "..#....",
        "....#..",
        ".#....#",
        "...#...",
        "#....#.",
        "..#....",
        "....#..",
    };

    try std.testing.expectEqual(@as(u64, 6), try solvePart2(allocator, &test_input_6_1));
    try std.testing.expectEqual(@as(u64, 6), try solvePart2(allocator, &test_input_6_2));

    const test_input_196_1 = [_][]const u8{
        "#######",
        "#######",
        "#######",
        "#######",
        "#######",
        "#######",
        "#######",
    };
    try std.testing.expectEqual(@as(u64, 196), try solvePart2(allocator, &test_input_196_1));
}
