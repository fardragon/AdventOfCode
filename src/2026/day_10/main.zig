const std = @import("std");
const common = @import("common");
const common_input = common.input;
const Direction = common.Direction;

const Field = enum {
    Path,
    Crystal,
    Shelter,
};

const Grid = common.grid.Grid(Field);

const Region = struct {
    map: Grid,
    robots: std.ArrayList(isize),

    fn deinit(self: *@This(), allocator: std.mem.Allocator) void {
        self.map.data.deinit(allocator);
        self.robots.deinit(allocator);
    }
};

fn parseInput(allocator: std.mem.Allocator, input: []const []const u8) !std.ArrayList(Region) {
    var regions: std.ArrayList(Region) = .empty;
    errdefer {
        for (regions.items) |*region| {
            region.deinit(allocator);
        }
        regions.deinit(allocator);
    }

    var map_data: ?Grid.Container = null;
    var robots_data: ?std.ArrayList(isize) = null;
    var width: ?usize = null;
    var height: ?usize = null;

    errdefer {
        if (map_data) |*d| {
            d.deinit(allocator);
        }
        if (robots_data) |*r| {
            r.deinit(allocator);
        }
    }

    for (input) |line| {
        if (line.len == 0) {
            if (map_data != null) {
                try regions.append(allocator, Region{
                    .map = Grid{
                        .data = map_data.?,
                        .height = height.?,
                        .width = width.?,
                    },
                    .robots = robots_data.?,
                });

                map_data = null;
                robots_data = null;
                width = null;
                height = null;
            }

            continue;
        }

        if (map_data == null) {
            map_data = .empty;
            robots_data = .empty;
            width = line.len;
            height = 0;
        }

        if (line.len != width.?) return error.InvalidInput;

        for (line) |c| {
            switch (c) {
                '.' => {
                    try map_data.?.append(allocator, .Path);
                },
                '#' => {
                    try map_data.?.append(allocator, .Crystal);
                },
                'S' => {
                    try map_data.?.append(allocator, .Shelter);
                },
                '@' => {
                    try map_data.?.append(allocator, .Path);
                    try robots_data.?.append(allocator, @intCast(map_data.?.items.len - 1));
                },
                else => return error.InvalidInput,
            }
        }

        height.? += 1;
    }

    if (map_data != null) {
        try regions.append(allocator, Region{
            .map = Grid{
                .data = map_data.?,
                .height = height.?,
                .width = width.?,
            },
            .robots = robots_data.?,
        });
    }

    return regions;
}

fn buildMoves(allocator: std.mem.Allocator, map: *const Grid) ![][Direction.all().len]usize {
    const moves = try allocator.alloc([Direction.all().len]usize, map.len());
    errdefer allocator.free(moves);

    for (0..map.len()) |position| {
        const current_x, const current_y = try map.mapToXY(@intCast(position));

        for (Direction.all(), 0..) |direction, direction_index| {
            const dx, const dy = direction.toOffset();
            const next_x = current_x + dx;
            const next_y = current_y + dy;

            moves[position][direction_index] = position;
            if (map.get(next_x, next_y)) |next_tile| {
                if (next_tile == .Crystal) continue;

                moves[position][direction_index] = @intCast(try map.mapToIndex(next_x, next_y));
            }
        }
    }

    return moves;
}

fn calculateDistances(
    allocator: std.mem.Allocator,
    map: *const Grid,
    moves: [][Direction.all().len]usize,
) ![]u64 {
    const distances = try allocator.alloc(u64, map.len());
    errdefer allocator.free(distances);
    @memset(distances, std.math.maxInt(u64));

    var queue: std.Deque(usize) = .empty;
    defer queue.deinit(allocator);

    for (map.data.items, 0..) |tile, position| {
        if (tile != .Shelter) continue;
        distances[position] = 0;
        try queue.pushBack(allocator, position);
    }

    while (queue.popFront()) |position| {
        for (moves[position]) |next_position| {
            if (distances[next_position] != std.math.maxInt(u64)) continue;

            distances[next_position] = distances[position] + 1;
            try queue.pushBack(allocator, next_position);
        }
    }

    return distances;
}

fn solveRegionPart1(allocator: std.mem.Allocator, region: *const Region) !u64 {
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const temporary_allocator = arena.allocator();

    const moves = try buildMoves(temporary_allocator, &region.map);
    const distances = try calculateDistances(temporary_allocator, &region.map, moves);

    var result: u64 = 0;
    for (region.robots.items) |robot| {
        const distance = distances[@intCast(robot)];
        if (distance == std.math.maxInt(u64)) return error.NoSolution;
        result += distance;
    }

    return result;
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var regions = try parseInput(allocator, input);
    defer {
        for (regions.items) |*r| {
            r.deinit(allocator);
        }
        regions.deinit(allocator);
    }

    var score: u64 = 1;

    for (regions.items) |region| {
        const region_score = try solveRegionPart1(allocator, &region);
        score = score * region_score;
    }

    return score;
}

const StateContext = struct {
    pub fn hash(_: StateContext, state: []const usize) u64 {
        var hasher = std.hash.Wyhash.init(0);
        for (state) |position| {
            hasher.update(std.mem.asBytes(&position));
        }
        return hasher.final();
    }

    pub fn eql(_: StateContext, a: []const usize, b: []const usize) bool {
        return std.mem.eql(usize, a, b);
    }
};

const QueueItem = struct {
    state: []const usize,
    distance: u64,
    heuristic: u64,

    fn compare(_: void, a: QueueItem, b: QueueItem) std.math.Order {
        const a_score = a.distance + a.heuristic;
        const b_score = b.distance + b.heuristic;
        const score_order = std.math.order(a_score, b_score);
        if (score_order != .eq) return score_order;

        const heuristic_order = std.math.order(a.heuristic, b.heuristic);
        if (heuristic_order != .eq) return heuristic_order;

        return std.math.order(a.distance, b.distance);
    }
};

fn stateHeuristic(state: []const usize, distances: []const u64) !u64 {
    var result: u64 = 0;

    for (state) |position| {
        const distance = distances[position];
        if (distance == std.math.maxInt(u64)) return error.NoSolution;
        result = @max(result, distance);
    }

    return result;
}

fn solveRegionPart2(allocator: std.mem.Allocator, region: *const Region) !u64 {
    if (region.robots.items.len == 0) return error.InvalidInput;

    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const temporary_allocator = arena.allocator();

    const moves = try buildMoves(temporary_allocator, &region.map);
    const distances = try calculateDistances(temporary_allocator, &region.map, moves);

    const start = try temporary_allocator.alloc(usize, region.robots.items.len);
    for (region.robots.items, 0..) |robot, index| {
        start[index] = @intCast(robot);
    }

    const start_heuristic = try stateHeuristic(start, distances);
    var best = std.HashMap([]const usize, u64, StateContext, std.hash_map.default_max_load_percentage).init(temporary_allocator);
    defer best.deinit();
    try best.put(start, 0);

    var queue: std.PriorityQueue(QueueItem, void, QueueItem.compare) = .empty;
    defer queue.deinit(temporary_allocator);
    try queue.push(temporary_allocator, .{
        .state = start,
        .distance = 0,
        .heuristic = start_heuristic,
    });

    const next_state = try temporary_allocator.alloc(usize, start.len);

    while (queue.pop()) |current| {
        const best_distance = best.get(current.state) orelse continue;
        if (current.distance != best_distance) continue;
        if (current.heuristic == 0) return current.distance;

        const next_distance = current.distance + 1;

        for (0..Direction.all().len) |direction_index| {
            for (current.state, 0..) |position, robot_index| {
                next_state[robot_index] = moves[position][direction_index];
            }

            if (std.mem.eql(usize, current.state, next_state)) continue;
            if (best.get(next_state)) |known_distance| {
                if (next_distance >= known_distance) continue;
            }

            const next_heuristic = try stateHeuristic(next_state, distances);
            const owned_state = try temporary_allocator.dupe(usize, next_state);
            try best.put(owned_state, next_distance);
            try queue.push(temporary_allocator, .{
                .state = owned_state,
                .distance = next_distance,
                .heuristic = next_heuristic,
            });
        }
    }

    return error.NoSolution;
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var regions = try parseInput(allocator, input);
    defer {
        for (regions.items) |*r| {
            r.deinit(allocator);
        }
        regions.deinit(allocator);
    }

    var score: u64 = 1;

    for (regions.items) |*region| {
        const region_score = try solveRegionPart2(allocator, region);
        score *= region_score;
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

const test_input = [_][]const u8{
    "###################",
    "#@#...#@....#@....#",
    "#.#.#.#.###.#.#####",
    "#...#.#.#.#.#.#...#",
    "#.#####.#.#.#.#.#.#",
    "#....S#...#S#...#S#",
    "###################",
    "",
    "#########################",
    "#@..#.#@....#@..#.#@....#",
    "#.###.#.#####.#.#.#####.#",
    "#.....#.#...#.#.#.#.#...#",
    "#####.#.#.###.###.#.#.###",
    "#....S#....S#....S#....S#",
    "#########################",
    "",
    "#########################",
    "#@..#...#@....#.#@......#",
    "#.#.#.#.#.#####.#.#.#####",
    "#.#...#.#.#.....#.#.....#",
    "#.#######.#.###.#.#####.#",
    "#...#...#.#...#.#.#...#.#",
    "#.#.#.###.###.#.#.###.#.#",
    "#.#....S#.....#S#...#..S#",
    "#########################",
};

test "solve part 1 test" {
    const allocator = std.testing.allocator;
    const result = try solvePart1(allocator, &test_input);

    try std.testing.expectEqual(@as(u64, 48384), result);
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const result = try solvePart2(allocator, &test_input);

    try std.testing.expectEqual(@as(u64, 21 * 16 * 34), result);
}
