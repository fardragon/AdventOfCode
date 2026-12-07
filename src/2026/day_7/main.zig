const std = @import("std");
const common_input = @import("common").input;

const Coord = std.math.Complex(f64);
const System = struct {
    data: std.ArrayList(std.ArrayList(Coord)) = .empty,
    columns: usize = 0,
    rows: usize = 0,

    const Self = @This();

    pub const empty = Self{};

    fn deinit(self: *Self, allocator: std.mem.Allocator) void {
        for (self.data.items) |*entry| {
            entry.deinit(allocator);
        }
        self.data.deinit(allocator);
    }

    fn appendRow(self: *Self, allocator: std.mem.Allocator, width: usize) ![]Coord {
        if (self.columns == 0) {
            self.columns = width;
        } else if (self.columns != width) {
            return error.LogicError;
        }

        try self.data.append(allocator, .empty);
        try self.data.lastPtr().?.appendNTimes(allocator, .init(0, 0), self.columns);

        self.rows += 1;

        return self.data.lastPtr().?.items;
    }

    fn isZero(self: *const Self, row: usize, column: usize) !bool {
        if (row >= self.rows or column >= self.columns) return error.OutOfBounds;

        return self.data.items[row].items[column].magnitude() < std.math.floatEps(f64);
    }

    fn swapRows(self: *Self, row_a: usize, row_b: usize) !void {
        if (row_a >= self.rows or row_b >= self.rows) return error.OutOfBounds;

        if (row_a == row_b) return;

        const s = self.data.items[row_a].items;
        self.data.items[row_a].items = self.data.items[row_b].items;
        self.data.items[row_b].items = s;
    }

    fn mulRow(self: *Self, row: usize, multiplier: Coord) !void {
        if (row >= self.rows) return error.OutOfBounds;

        for (self.data.items[row].items) |*cell| {
            cell.* = cell.mul(multiplier);
        }
    }

    fn getCell(self: *const Self, row: usize, column: usize) !Coord {
        if (row >= self.rows or column >= self.columns) return error.OutOfBounds;

        return self.data.items[row].items[column];
    }

    fn addRow(self: *Self, dest: usize, multiplier: Coord, src: usize) !void {
        if (dest >= self.rows or src >= self.rows) return error.OutOfBounds;

        if (multiplier.magnitude() < std.math.floatEps(f64)) return;

        var ix: usize = 0;
        while (ix < self.columns) : (ix += 1) {
            self.data.items[dest].items[ix] = self.data.items[dest].items[ix].add((multiplier.mul(try self.getCell(src, ix))));
        }
    }
};

fn parseBetween(line: []const u8) [3][]const u8 {
    var result: [3][]const u8 = undefined;

    var it = std.mem.splitScalar(u8, line, ' ');

    var index: usize = 0;
    while (it.next()) |part| : (index += 1) {
        if (index == 0) {
            result[0] = part;
        } else if (index == 3) {
            result[1] = part;
        } else if (index == 5) {
            result[2] = part;
        }
    }
    std.debug.assert(index == 6);

    return result;
}

fn parseAt(line: []const u8) !struct { []const u8, Coord } {
    var result1: []const u8 = undefined;
    var result2: Coord = undefined;

    var it = std.mem.splitScalar(u8, line, ' ');

    var index: usize = 0;
    while (it.next()) |part| : (index += 1) {
        if (index == 0) {
            result1 = part;
        } else if (index == 3) {
            var it2 = std.mem.splitScalar(u8, part, ',');

            result2 = .init(
                try std.fmt.parseFloat(f64, it2.next().?),
                try std.fmt.parseFloat(f64, it2.next().?),
            );
        }
    }

    std.debug.assert(index == 4);

    return .{ result1, result2 };
}

fn parseIs(line: []const u8) !struct { [2][]const u8, Coord } {
    var result1: [2][]const u8 = undefined;
    var result2: Coord = undefined;

    var it = std.mem.splitScalar(u8, line, ' ');

    var index: usize = 0;
    while (it.next()) |part| : (index += 1) {
        if (index == 0) {
            result1[0] = part;
        } else if (index == 2) {
            var it2 = std.mem.splitScalar(u8, part, ',');

            // std.debug.print("Parsing index 2 of parseIs: {s}\n", .{part});

            result2 = .init(
                try std.fmt.parseFloat(f64, it2.next().?),
                try std.fmt.parseFloat(f64, it2.next().?),
            );
        } else if (index == 4) {
            result1[1] = part;
        }
    }

    std.debug.assert(index == 5);

    return .{ result1, result2 };
}

fn parseInput(allocator: std.mem.Allocator, input: []const []const u8, solve_for: []const u8) !System {
    var system: System = .empty;
    errdefer system.deinit(allocator);

    const Seen = struct {
        data: std.ArrayList([]const u8) = .empty,

        fn add(self: *@This(), alloc: std.mem.Allocator, variable: []const u8) !void {
            if (self.indexOf(variable) == null) {
                try self.data.append(alloc, variable);
            }
        }

        fn indexOf(self: *const @This(), variable: []const u8) ?usize {
            for (self.data.items, 0..) |entry, ix| {
                if (std.mem.eql(u8, entry, variable)) {
                    return ix;
                }
            }

            return null;
        }

        fn count(self: *const @This()) usize {
            return self.data.items.len;
        }

        fn deinit(self: *@This(), alloc: std.mem.Allocator) void {
            self.data.deinit(alloc);
        }
    };

    var seen_variables: Seen = .{};
    defer seen_variables.deinit(allocator);

    try seen_variables.add(allocator, solve_for);

    for (input) |line| {
        if (std.mem.find(u8, line, "is between") != null) {
            const locations = parseBetween(line);

            for (locations) |location| {
                try seen_variables.add(allocator, location);
            }
        } else if (std.mem.find(u8, line, "is at") != null) {
            const location, _ = try parseAt(line);
            try seen_variables.add(allocator, location);
        } else if (std.mem.find(u8, line, "is") != null) {
            const locations, _ = try parseIs(line);
            for (locations) |location| {
                try seen_variables.add(allocator, location);
            }
        } else return error.InvalidInput;
    }

    // std.debug.print("{any}\n", .{seen_variables.data});

    const variables = seen_variables.count();
    const columns = variables + 1;

    for (input) |line| {
        var row = try system.appendRow(allocator, columns);

        if (std.mem.find(u8, line, "is between") != null) {
            const locations = parseBetween(line);
            row[seen_variables.indexOf(locations[0]).?] = .init(2, 0);
            row[seen_variables.indexOf(locations[1]).?] = .init(-1, 0);
            row[seen_variables.indexOf(locations[2]).?] = .init(-1, 0);
        } else if (std.mem.find(u8, line, "is at") != null) {
            const location, const coords = try parseAt(line);
            row[seen_variables.indexOf(location).?] = .init(1, 0);
            row[variables] = coords;
        } else if (std.mem.find(u8, line, "is") != null) {
            const locations, const offset = try parseIs(line);
            row[seen_variables.indexOf(locations[0]).?] = .init(1, 0);
            row[seen_variables.indexOf(locations[1]).?] = .init(-1, 0);
            row[variables] = offset;
        } else return error.InvalidInput;
    }

    return system;
}

fn solveFor(allocator: std.mem.Allocator, input: []const []const u8, target: []const u8) ![2]i64 {
    var system = try parseInput(allocator, input, target);
    defer system.deinit(allocator);

    const crow = system.rows;
    const ccol = system.columns;
    var irow: usize = 0;
    var icol: usize = 0;

    while (icol < ccol - 1 and irow < crow) {
        const pivot =
            for (irow..crow) |jrow| {
                if (!try system.isZero(jrow, icol)) {
                    try system.swapRows(irow, jrow);
                    break true;
                }
            } else false;

        if (!pivot) {
            icol += 1;
            continue;
        }

        try system.mulRow(irow, (try system.getCell(irow, icol)).reciprocal());

        for (0..crow) |jrow| {
            if (irow != jrow) {
                try system.addRow(jrow, (try system.getCell(jrow, icol)).neg(), irow);
            }
        }

        irow += 1;
        icol += 1;
    }

    const solution = try system.getCell(0, system.columns - 1);

    return .{ @trunc(solution.re), @trunc(solution.im) };
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) ![2]i64 {
    return solveFor(allocator, input, "SHOVEL");
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) ![2]i64 {
    return solveFor(allocator, input, "X");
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
    std.debug.print("Part 1 solution: {d},{d}\n", .{ part_1[0], part_1[1] });
    const part_2 = try solvePart2(allocator, input.items);
    std.debug.print("Part 2 solution: {d},{d}\n", .{ part_2[0], part_2[1] });
}

test "solve part 1 test" {
    const allocator = std.testing.allocator;
    const test_input_1 = [_][]const u8{
        "A is at 10606,13707",
        "B is +17,-161 from A",
        "C is -91,+60 from D",
        "E is at 10379,13888",
        "G is +0,-0 from H",
        "SHOVEL is between F and C",
        "F is at 9960,13817",
        "D is between E and B",
    };

    try std.testing.expectEqual(@as([2]i64, .{ 10185, 13797 }), try solvePart1(allocator, &test_input_1));
}

test "solve part 2 test" {}
