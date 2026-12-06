const std = @import("std");
const common_input = @import("common").input;
const HashSet = @import("common").AutoHashSet;

const Distances = std.array_hash_map.Auto(usize, HashSet(u16));
const Coordinates = std.array_hash_map.Auto(u16, [2]usize);

const Grid = struct {
    data: std.array_hash_map.Auto(u16, std.ArrayList(u16)) = .empty,

    const Self = @This();

    fn addConnection(self: *Self, allocator: std.mem.Allocator, a: u16, b: u16) !void {
        var a_lookup = try self.data.getOrPut(allocator, a);
        if (a_lookup.found_existing) {
            try a_lookup.value_ptr.append(allocator, b);
        } else {
            a_lookup.value_ptr.* = .empty;
            try a_lookup.value_ptr.append(allocator, b);
        }

        var b_lookup = try self.data.getOrPut(allocator, b);
        if (b_lookup.found_existing) {
            try b_lookup.value_ptr.append(allocator, a);
        } else {
            b_lookup.value_ptr.* = .empty;
            try b_lookup.value_ptr.append(allocator, a);
        }
    }

    fn getNeighbours(self: *const Self, point: u16) ![]const u16 {
        if (self.data.get(point)) |n| {
            return n.items;
        } else {
            return error.NoPoint;
        }
    }

    fn deinit(self: *Self, allocator: std.mem.Allocator) void {
        var it = self.data.iterator();
        while (it.next()) |*entry| {
            entry.value_ptr.deinit(allocator);
        }
        self.data.deinit(allocator);
    }
};

fn parseGrid(allocator: std.mem.Allocator, input: []const []const u8) !Grid {
    var grid = Grid{};
    errdefer grid.deinit(allocator);

    for (input) |line| {
        var outer_split = std.mem.splitScalar(u8, line, '-');

        const source = try std.fmt.parseInt(u16, outer_split.next().?, 10);

        var inner_split = std.mem.splitScalar(u8, outer_split.next().?, ',');

        while (inner_split.next()) |target_str| {
            const target = try std.fmt.parseInt(u16, target_str, 10);

            try grid.addConnection(allocator, source, target);
        }
    }

    return grid;
}

fn calculateDistances(allocator: std.mem.Allocator, grid: *const Grid, starting_point: u16) !std.array_hash_map.Auto(usize, HashSet(u16)) {
    var distances: std.array_hash_map.Auto(usize, HashSet(u16)) = .empty;
    errdefer {
        var it = distances.iterator();
        while (it.next()) |entry| {
            entry.value_ptr.deinit();
        }
        distances.deinit(allocator);
    }

    var visited = HashSet(u16).init(allocator);
    defer visited.deinit();

    try distances.putNoClobber(allocator, 0, HashSet(u16).init(allocator));
    try distances.getPtr(0).?.put(starting_point);

    var queue: std.Deque(struct { u16, usize }) = .empty;
    defer queue.deinit(allocator);

    try visited.put(starting_point);
    try queue.pushBack(allocator, .{ starting_point, 0 });

    while (queue.popFront()) |q_entry| {
        const current_node, const current_distance = q_entry;

        for (try grid.getNeighbours(current_node)) |neighbour| {
            if (visited.contains(neighbour)) continue;

            var distances_entry = try distances.getOrPut(allocator, current_distance + 1);
            if (distances_entry.found_existing) {
                try distances_entry.value_ptr.put(neighbour);
            } else {
                distances_entry.value_ptr.* = .init(allocator);
                try distances_entry.value_ptr.put(neighbour);
            }
            try queue.pushBack(allocator, .{ neighbour, current_distance + 1 });
            try visited.put(neighbour);
        }
    }

    return distances;
}

fn manhattan(r1: usize, c1: usize, r2: usize, c2: usize) usize {
    const row_distance = @abs(@as(isize, @intCast(r1)) - @as(isize, @intCast(r2)));
    const col_distance = @abs(@as(isize, @intCast(c1)) - @as(isize, @intCast(c2)));
    return @intCast(row_distance + col_distance);
}

fn buildCoordinates(
    allocator: std.mem.Allocator,
    grid: *const Grid,
    side_length: usize,
    corners: [4]u16,
    permutation: [4]u16,
    distance_sets: *const [4]Distances,
) !?Coordinates {
    var coordinates: Coordinates = .empty;
    errdefer coordinates.deinit(allocator);

    for (0..side_length) |row| {
        for (0..side_length) |col| {
            var candidates = HashSet(u16).init(allocator);
            defer candidates.deinit();

            const target_distances = [4]usize{
                manhattan(row, col, 0, 0),
                manhattan(row, col, 0, side_length - 1),
                manhattan(row, col, side_length - 1, 0),
                manhattan(row, col, side_length - 1, side_length - 1),
            };

            var grid_it = grid.data.iterator();
            while (grid_it.next()) |entry| {
                const node = entry.key_ptr.*;
                var matches = true;

                for (0..4) |corner_index| {
                    const permuted_corner = permutation[corner_index];
                    var original_corner_index: usize = undefined;
                    var found_corner = false;
                    for (corners, 0..) |corner, index| {
                        if (corner == permuted_corner) {
                            original_corner_index = index;
                            found_corner = true;
                            break;
                        }
                    }
                    if (!found_corner) return null;

                    const distance_set = distance_sets[original_corner_index].get(target_distances[corner_index]) orelse {
                        matches = false;
                        break;
                    };

                    if (!distance_set.contains(node)) {
                        matches = false;
                        break;
                    }
                }

                if (matches) try candidates.put(node);
            }

            if (candidates.count() != 1) {
                coordinates.deinit(allocator);
                return null;
            }

            var candidate_it = candidates.iterator();
            const candidate = candidate_it.next().?;

            try coordinates.putNoClobber(allocator, candidate.*, .{ row, col });
        }
    }

    if (coordinates.count() != grid.data.count()) {
        coordinates.deinit(allocator);
        return null;
    }
    return coordinates;
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var grid = try parseGrid(allocator, input);
    defer grid.deinit(allocator);

    // find corners
    var corner_it: usize = 0;
    var corners: [4]u16 = undefined;

    {
        var it = grid.data.iterator();
        while (it.next()) |entry| {
            if (entry.value_ptr.items.len == 2) {
                if (corner_it >= corners.len) return error.LogicError;

                corners[corner_it] = entry.key_ptr.*;
                corner_it += 1;
            }
        }
    }

    if (corner_it != corners.len) return error.LogicError;
    // std.debug.print("Found corners: {any}\n", .{corners});

    const side_length = std.math.sqrt(grid.data.count());

    // std.debug.print("Target length: {d}\n", .{side_length - 1});

    var candidates: std.array_hash_map.Auto(u16, usize) = .empty;
    defer candidates.deinit(allocator);

    for (corners) |corner| {
        var distances = try calculateDistances(allocator, &grid, corner);

        defer {
            var it = distances.iterator();
            while (it.next()) |entry| {
                entry.value_ptr.deinit();
            }
            distances.deinit(allocator);
        }

        // std.debug.print("Calculated distances for corner {d}: ", .{corner});
        // var distances_it = distances.iterator();
        // while (distances_it.next()) |entry| {
        //     std.debug.print(" {d}->", .{entry.key_ptr.*});
        //     var internal_it = entry.value_ptr.iterator();
        //     while (internal_it.next()) |d| {
        //         std.debug.print(" {d}", .{d.*});
        //     }
        //     std.debug.print(" | ", .{});
        // }
        // std.debug.print("\n", .{});

        if (distances.get(side_length - 1)) |target_distance| {
            var it = target_distance.iterator();
            while (it.next()) |candidate| {
                const entry = try candidates.getOrPut(allocator, candidate.*);
                if (entry.found_existing) {
                    entry.value_ptr.* += 1;
                } else {
                    entry.value_ptr.* = 1;
                }
            }
        } else return error.LogicError;
    }

    var candidates_it = candidates.iterator();
    while (candidates_it.next()) |entry| {
        if (entry.value_ptr.* == 4) {
            return entry.key_ptr.*;
        }
    }

    return error.NoSolution;
}

const KnownNode = struct {
    node: u16,
    row: i64,
    col: i64,
};

fn solvePart2For(
    allocator: std.mem.Allocator,
    input: []const []const u8,
    target_node: u16,
    known_nodes: [3]KnownNode,
) ![2]i64 {
    var grid = try parseGrid(allocator, input);
    defer grid.deinit(allocator);

    var corner_count: usize = 0;
    var corners: [4]u16 = undefined;
    var grid_it = grid.data.iterator();
    while (grid_it.next()) |entry| {
        if (entry.value_ptr.items.len == 2) {
            if (corner_count >= corners.len) return error.LogicError;
            corners[corner_count] = entry.key_ptr.*;
            corner_count += 1;
        }
    }
    if (corner_count != corners.len) return error.LogicError;

    const side_length = std.math.sqrt(grid.data.count());

    var distance_sets: [4]Distances = @splat(.empty);
    errdefer {
        for (&distance_sets) |*set| {
            if (set.count() == 0) {
                set.deinit(allocator);
                continue;
            }
            var set_it = set.iterator();
            while (set_it.next()) |entry| {
                entry.value_ptr.deinit();
            }
            set.deinit(allocator);
        }
    }

    for (&corners, 0..) |*corner, index| {
        distance_sets[index] = try calculateDistances(allocator, &grid, corner.*);
    }
    defer {
        for (&distance_sets) |*set| {
            if (set.count() == 0) {
                set.deinit(allocator);
                continue;
            }
            var set_it = set.iterator();
            while (set_it.next()) |entry| {
                entry.value_ptr.deinit();
            }
            set.deinit(allocator);
        }
    }

    for (0..4) |a| {
        for (0..4) |b| {
            if (b == a) continue;
            for (0..4) |c| {
                if (c == a or c == b) continue;
                for (0..4) |d| {
                    if (d == a or d == b or d == c) continue;

                    const permutation = [4]u16{
                        corners[a],
                        corners[b],
                        corners[c],
                        corners[d],
                    };

                    var north_west_index: usize = undefined;
                    var found_north_west = false;
                    for (corners, 0..) |corner, index| {
                        if (corner == permutation[0]) {
                            north_west_index = index;
                            found_north_west = true;
                            break;
                        }
                    }
                    if (!found_north_west) continue;

                    const north_west_distances = distance_sets[north_west_index]
                        .get(side_length - 1) orelse continue;

                    if (!north_west_distances.contains(permutation[1])) continue;
                    if (!north_west_distances.contains(permutation[2])) continue;

                    var coordinates = try buildCoordinates(
                        allocator,
                        &grid,
                        side_length,
                        corners,
                        permutation,
                        &distance_sets,
                    ) orelse continue;
                    defer coordinates.deinit(allocator);

                    var row_offset: ?i64 = null;
                    var col_offset: ?i64 = null;
                    var matches_known = true;

                    for (known_nodes) |known| {
                        const canonical = coordinates.get(known.node) orelse {
                            matches_known = false;
                            break;
                        };

                        const current_row_offset = known.row - @as(i64, @intCast(canonical[0]));
                        const current_col_offset = known.col - @as(i64, @intCast(canonical[1]));

                        if (row_offset) |offset| {
                            if (offset != current_row_offset) {
                                matches_known = false;
                                break;
                            }
                        } else {
                            row_offset = current_row_offset;
                        }

                        if (col_offset) |offset| {
                            if (offset != current_col_offset) {
                                matches_known = false;
                                break;
                            }
                        } else {
                            col_offset = current_col_offset;
                        }
                    }

                    if (!matches_known) continue;

                    const target = coordinates.get(target_node) orelse {
                        continue;
                    };

                    const result = [2]i64{
                        @as(i64, @intCast(target[0])) + row_offset.?,
                        @as(i64, @intCast(target[1])) + col_offset.?,
                    };
                    return result;
                }
            }
        }
    }

    return error.NoSolution;
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) ![2]i64 {
    const known_nodes = [3]KnownNode{
        .{ .node = 1, .row = 47, .col = 30 },
        .{ .node = 2, .row = 29, .col = 59 },
        .{ .node = 3, .row = 56, .col = 35 },
    };
    return solvePart2For(allocator, input, 2026, known_nodes);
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
    const part2 = try solvePart2(allocator, input.items);
    std.debug.print("Part 2 solution: {d},{d}\n", .{ part2[0], part2[1] });
}

test "solve part 1 test" {
    const allocator = std.testing.allocator;
    const test_input_1 = [_][]const u8{
        "7-8",
        "6-9,8",
        "1-4,6",
        "5-7,6,2",
        "9-2,4",
        "3-1",
        "8-3",
    };

    try std.testing.expectEqual(@as(u64, 6), try solvePart1(allocator, &test_input_1));
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const test_input_1 = [_][]const u8{
        "7-8",
        "6-9,8",
        "1-4,6",
        "5-7,6,2",
        "9-2,4",
        "3-1",
        "8-3",
    };

    const known_nodes = [3]KnownNode{
        .{ .node = 1, .row = 11, .col = 20 },
        .{ .node = 2, .row = 10, .col = 22 },
        .{ .node = 3, .row = 12, .col = 20 },
    };
    const result = try solvePart2For(allocator, &test_input_1, 7, known_nodes);
    try std.testing.expectEqual(@as(i64, 12), result[0]);
    try std.testing.expectEqual(@as(i64, 22), result[1]);
}
