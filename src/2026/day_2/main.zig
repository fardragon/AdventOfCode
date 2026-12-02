const std = @import("std");
const common_input = @import("common").input;

const Waypoint = enum(u8) {
    Red = 0,
    Orange = 1,
    Yellow = 2,
    Green = 3,
    Blue = 4,
    Violet = 5,
};

fn parseProgram(allocator: std.mem.Allocator, input: []const []const u8) !std.ArrayList(Waypoint) {
    std.debug.assert(input.len == 1);

    var waypoints: std.ArrayList(Waypoint) = .empty;
    try waypoints.ensureTotalCapacity(allocator, input[0].len);

    errdefer waypoints.deinit(allocator);

    for (input[0]) |c| {
        switch (c) {
            'r' => waypoints.appendAssumeCapacity(Waypoint.Red),
            'o' => waypoints.appendAssumeCapacity(Waypoint.Orange),
            'y' => waypoints.appendAssumeCapacity(Waypoint.Yellow),
            'g' => waypoints.appendAssumeCapacity(Waypoint.Green),
            'b' => waypoints.appendAssumeCapacity(Waypoint.Blue),
            'v' => waypoints.appendAssumeCapacity(Waypoint.Violet),
            else => return error.InvalidInput,
        }
    }

    return waypoints;
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var waypoints = try parseProgram(allocator, input);
    defer waypoints.deinit(allocator);

    var position = Waypoint.Red;
    var total_distance: u64 = 0;

    for (waypoints.items) |next| {
        const current = @as(u8, @intCast(@backingInt(position)));
        const target = @as(u8, @intCast(@backingInt(next)));
        const distance = (target + 6 - current) % 6;
        total_distance += if (distance == 0) 6 else distance;

        // std.debug.print("Position: {} Next: {} Distance: {}\n", .{ position, next, distance });
        position = next;
    }

    return total_distance;
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var waypoints = try parseProgram(allocator, input);
    defer waypoints.deinit(allocator);

    var map: std.array_hash_map.Auto(Waypoint, usize) = .empty;
    defer map.deinit(allocator);

    try map.entries.ensureTotalCapacity(allocator, waypoints.items.len);

    for (waypoints.items) |waypoint| {
        const entry = map.getOrPutAssumeCapacity(waypoint);
        if (entry.found_existing) {
            entry.value_ptr.* += 1;
        } else {
            entry.value_ptr.* = 1;
        }
    }

    var position = Waypoint.Red;

    var total_distance: u64 = 0;

    for (0..waypoints.items.len) |_| {
        var distance: u8 = 6;
        while (distance > 0) : (distance -= 1) {
            const target_index = (@backingInt(position) + distance) % 6;
            const target: Waypoint = @fromBackingInt(@intCast(target_index));

            if (map.getEntry(target)) |entry| {
                // std.debug.print("Position: {} Target: {} Distance: {}\n", .{ position, target, distance });

                total_distance += distance;
                position = target;

                if (entry.value_ptr.* == 1) {
                    _ = map.swapRemove(target);
                } else {
                    entry.value_ptr.* -= 1;
                }

                break;
            }
        }
    }

    return total_distance;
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
    const test_input_1 = [_][]const u8{
        "obbvb",
    };

    const test_input_2 = [_][]const u8{
        "roygbv",
    };

    const test_input_3 = [_][]const u8{
        "vbgyor",
    };

    const test_input_4 = [_][]const u8{
        "vvvvvv",
    };

    try std.testing.expectEqual(@as(u64, 16), try solvePart1(allocator, &test_input_1));
    try std.testing.expectEqual(@as(u64, 11), try solvePart1(allocator, &test_input_2));
    try std.testing.expectEqual(@as(u64, 30), try solvePart1(allocator, &test_input_3));
    try std.testing.expectEqual(@as(u64, 35), try solvePart1(allocator, &test_input_4));
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const test_input_1 = [_][]const u8{
        "rybryb",
    };

    const test_input_2 = [_][]const u8{
        "vrvbvg",
    };

    const test_input_3 = [_][]const u8{
        "groovyyoyo",
    };

    const test_input_4 = [_][]const u8{
        "roygbvroygbvroygbv",
    };

    try std.testing.expectEqual(@as(u64, 32), try solvePart2(allocator, &test_input_1));
    try std.testing.expectEqual(@as(u64, 33), try solvePart2(allocator, &test_input_2));
    try std.testing.expectEqual(@as(u64, 55), try solvePart2(allocator, &test_input_3));
    try std.testing.expectEqual(@as(u64, 103), try solvePart2(allocator, &test_input_4));
}
