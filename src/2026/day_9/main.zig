const std = @import("std");
const common = @import("common");
const common_input = common.input;
const Direction = common.Direction;

const Field = enum {
    Obstruction,
    Damaged,
    Vertical,
    Horizontal,
    DownRight,
    DownLeft,
    UpRight,
    UpLeft,
};

const Grid = common.grid.Grid(Field);

fn parseGrid(allocator: std.mem.Allocator, input: []const []const u8) !Grid {
    const expected_width = input[0].len;

    var data = Grid.Container.empty;
    errdefer data.deinit(allocator);

    for (input) |line| {
        if (line.len != expected_width) return error.MalformedInput;

        for (line) |char| {
            switch (char) {
                '#' => try data.append(allocator, Field.Obstruction),
                '.' => try data.append(allocator, Field.Damaged),
                '|' => try data.append(allocator, Field.Vertical),
                '-' => try data.append(allocator, Field.Horizontal),
                'F' => try data.append(allocator, Field.DownRight),
                '7' => try data.append(allocator, Field.DownLeft),
                'L' => try data.append(allocator, Field.UpRight),
                'J' => try data.append(allocator, Field.UpLeft),

                else => return error.MalformedInput,
            }
        }
    }

    return Grid{
        .data = data,
        .height = input.len,
        .width = expected_width,
    };
}

fn isFieldBlocked(field: Field, dir: Direction) bool {
    return switch (field) {
        .Damaged => false,
        .Obstruction => true,
        .UpRight => (dir == .Left or dir == .Down),
        .UpLeft => (dir == .Right or dir == .Down),
        .DownLeft => (dir == .Up or dir == .Right),
        .DownRight => (dir == .Up or dir == .Left),
        .Vertical => (dir == .Right or dir == .Left),
        .Horizontal => (dir == .Up or dir == .Down),
    };
}

fn isDirectionBlocked(grid: *const Grid, index: isize, direction: Direction) bool {
    const dx, const dy = direction.toOffset();

    const x = (grid.mapToX(index) catch unreachable) + dx;
    const y = (grid.mapToY(index) catch unreachable) + dy;

    if (grid.get(x, y)) |field| {
        return isFieldBlocked(field, direction.flip());
    } else return true;
}

fn isConnectionForced(grid: *const Grid, index: isize, direction: Direction) bool {
    const dx, const dy = direction.toOffset();

    const x = (grid.mapToX(index) catch unreachable) + dx;
    const y = (grid.mapToY(index) catch unreachable) + dy;

    if (grid.get(x, y)) |field| {
        if (field == .Damaged or field == .Obstruction) return false;

        return !isFieldBlocked(field, direction.flip());
    } else return false;
}

fn fieldFromBlockedDirection(dir_a: Direction, dir_b: Direction) Field {
    var d_a = dir_a;
    var d_b = dir_b;
    if (@backingInt(d_b) < @backingInt(d_a)) {
        const tmp = d_a;
        d_a = d_b;
        d_b = tmp;
    }

    // zig fmt: off
    return if (d_a == .Up and d_b == .Right) .DownLeft 
      else if (d_a == .Up and d_b == .Down) .Horizontal
      else if (d_a == .Up and d_b == .Left) .DownRight
      else if (d_a == .Right and d_b == .Down) .UpLeft
      else if (d_a == .Right and d_b == .Left) .Vertical
      else if (d_a == .Down and d_b == .Left) .UpRight
      else unreachable;
    // zig fmt: on

}

fn fieldFromForcedConnection(dir_a: Direction, dir_b: Direction) Field {
    var d_a = dir_a;
    var d_b = dir_b;
    if (@backingInt(d_b) < @backingInt(d_a)) {
        const tmp = d_a;
        d_a = d_b;
        d_b = tmp;
    }

    // zig fmt: off
    return if (d_a == .Up and d_b == .Right) .UpRight 
      else if (d_a == .Up and d_b == .Down) .Vertical
      else if (d_a == .Up and d_b == .Left) .UpLeft
      else if (d_a == .Right and d_b == .Down) .DownRight
      else if (d_a == .Right and d_b == .Left) .Horizontal
      else if (d_a == .Down and d_b == .Left) .DownLeft
      else unreachable;
    // zig fmt: on

}

fn score_grid(grid: *const Grid) u64 {
    var score: u64 = 0;

    for (grid.data.items, 0..grid.data.items.len) |*field, uix| {
        const ix: isize = @intCast(uix);

        const x, const y = grid.mapToXY(ix) catch unreachable;

        const base: usize = switch (field.*) {
            .Vertical => 2,
            .Horizontal => 3,
            .DownRight => 5,
            .DownLeft => 7,
            .UpRight => 11,
            .UpLeft => 13,
            else => 0,
        };

        score += (1 + @as(usize, @intCast(y)) + 1000 * @as(usize, @intCast(x))) * base;
    }

    return score;
}

fn deduceGrid(input: *Grid) void {
    var blocked_neighbours: [4]Direction = undefined;
    var blocked_neighbours_count: usize = 0;
    var forced_connections: [4]Direction = undefined;
    var forced_connections_count: usize = 0;

    var cont = true;
    while (cont) {
        cont = false;
        for (input.data.items, 0..input.data.items.len) |*field, uix| {
            if (field.* != .Damaged) continue;

            const ix: isize = @intCast(uix);
            blocked_neighbours_count = 0;
            forced_connections_count = 0;

            for (Direction.all()) |dir| {
                if (isDirectionBlocked(input, ix, dir)) {
                    blocked_neighbours[blocked_neighbours_count] = dir;
                    blocked_neighbours_count += 1;
                }

                if (isConnectionForced(input, ix, dir)) {
                    forced_connections[forced_connections_count] = dir;
                    forced_connections_count += 1;
                }
            }

            if (blocked_neighbours_count == 2) {
                field.* = fieldFromBlockedDirection(blocked_neighbours[0], blocked_neighbours[1]);
                cont = true;
                continue;
            }

            if (forced_connections_count == 2) {
                field.* = fieldFromForcedConnection(forced_connections[0], forced_connections[1]);
                cont = true;
                continue;
            }
        }
    }
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var grid = try parseGrid(allocator, input);
    defer grid.data.deinit(allocator);

    deduceGrid(&grid);

    return score_grid(&grid);
}

fn countLoops(allocator: std.mem.Allocator, grid: *const Grid) !usize {
    var seen = try allocator.alloc(bool, grid.len());
    defer allocator.free(seen);
    @memset(seen, false);

    var loops: usize = 0;

    for (grid.data.items, 0..grid.data.items.len) |field, uix| {
        if (seen[uix] or field == .Damaged or field == .Obstruction) continue;

        var pending: std.ArrayList(isize) = .empty;
        defer pending.deinit(allocator);

        const start: isize = @intCast(uix);
        try pending.append(allocator, start);
        seen[uix] = true;
        var closed = true;

        while (pending.pop()) |location| {
            for (Direction.all()) |direction| {
                const location_ix: usize = @intCast(location);
                if (!isFieldBlocked(grid.data.items[location_ix], direction)) {
                    if (isDirectionBlocked(grid, location, direction)) {
                        closed = false;
                        continue;
                    }

                    const dx, const dy = direction.toOffset();
                    const grid_width: isize = @intCast(grid.width);
                    const x = @rem(location, grid_width) + dx;
                    const y = @divFloor(location, grid_width) + dy;
                    const neighbor = try grid.mapToIndex(x, y);
                    const neighbor_ix: usize = @intCast(neighbor);

                    if (grid.data.items[neighbor_ix] == .Damaged) {
                        closed = false;
                    } else if (!seen[neighbor_ix]) {
                        seen[neighbor_ix] = true;
                        try pending.append(allocator, neighbor);
                    }
                }
            }
        }

        if (closed) loops += 1;
    }

    return loops;
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var initial = try parseGrid(allocator, input);
    errdefer initial.data.deinit(allocator);

    deduceGrid(&initial);

    var empty_locations: std.ArrayList(isize) = .empty;
    defer empty_locations.deinit(allocator);

    for (initial.data.items, 0..initial.data.items.len) |field, uix| {
        if (field == .Damaged) {
            try empty_locations.append(allocator, @intCast(uix));
        }
    }

    var queue: std.Deque(Grid) = .empty;
    defer {
        var it = queue.iterator();
        while (it.nextPtr()) |item| {
            item.data.deinit(allocator);
        }
        queue.deinit(allocator);
    }
    try queue.pushBack(allocator, initial);
    initial.data = .empty;

    while (queue.popBack()) |*current| {
        var data_ptr = @constCast(&current.data);
        defer data_ptr.deinit(allocator);

        const loops = try countLoops(allocator, current);
        var empties: usize = 0;
        for (empty_locations.items) |location| {
            const ix: usize = @intCast(location);
            if (current.data.items[ix] == .Damaged) empties += 1;
        }

        if (loops == 1 and empties == 0) {
            return score_grid(current);
        }

        if (loops != 0 or empties == 0) continue;

        for (empty_locations.items) |location| {
            const ix: usize = @intCast(location);
            if (current.data.items[ix] != .Damaged) continue;

            var forced: [4]Direction = undefined;
            var forced_count: usize = 0;
            var blocked: [4]Direction = undefined;
            var blocked_count: usize = 0;
            for (Direction.all()) |direction| {
                if (isConnectionForced(current, location, direction)) {
                    forced[forced_count] = direction;
                    forced_count += 1;
                }
                if (isDirectionBlocked(current, location, direction)) {
                    blocked[blocked_count] = direction;
                    blocked_count += 1;
                }
            }
            if (forced_count == 0) continue;

            const candidates = [_]Field{
                .UpRight,
                .UpLeft,
                .DownLeft,
                .DownRight,
                .Vertical,
                .Horizontal,
            };

            candidates_loop: for (candidates) |candidate| {
                for (forced[0..forced_count]) |direction| {
                    if (isFieldBlocked(candidate, direction)) {
                        continue :candidates_loop;
                    }
                }

                for (blocked[0..blocked_count]) |direction| {
                    if (!isFieldBlocked(candidate, direction)) {
                        continue :candidates_loop;
                    }
                }

                var next = try current.clone(allocator);
                errdefer next.data.deinit(allocator);
                next.data.items[ix] = candidate;

                deduceGrid(&next);

                try queue.pushBack(allocator, next);
            }

            break;
        }
    }

    return error.NoCircuitFound;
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
    "...#..",
    "......",
    "F...F.",
    "L..7..",
    "......",
    "...#..",
};

const test_input_2 = [_][]const u8{
    "F-7",
    "|#|",
    "L-J",
};

const test_input_3 = [_][]const u8{
    "..........",
    ".|.F..|...",
    "..|....-..",
    "...L.F-..J",
    "L...#...-.",
    ".....-...|",
    "..7#L..|..",
    "|.........",
    "..||..-.-.",
    "..........",
};

test "solve part 1 test" {
    const allocator = std.testing.allocator;

    try std.testing.expectEqual(@as(u64, 290521), try solvePart1(allocator, &test_input));
    try std.testing.expectEqual(@as(u64, 50104), try solvePart1(allocator, &test_input_2));
    try std.testing.expectEqual(@as(u64, 1853455), try solvePart1(allocator, &test_input_3));
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;

    try std.testing.expectEqual(@as(u64, 662985), try solvePart2(allocator, &test_input));
    try std.testing.expectEqual(@as(u64, 50104), try solvePart2(allocator, &test_input_2));
    try std.testing.expectEqual(@as(u64, 2663193), try solvePart2(allocator, &test_input_3));
}
