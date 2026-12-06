const std = @import("std");
const common_input = @import("common").input;
const HashSet = @import("common").AutoHashSet;

const Button = union(enum) {
    Append: u8,
    Multiply: u8,
    Divide: u8,
    Replace: struct { u8, u8 },
    Octal: void,
    Backspace: void,

    fn apply(self: @This(), input: u64) !u64 {
        switch (self) {
            .Append => |val| {
                return input * 10 + val;
            },

            .Multiply => |val| {
                return input * val;
            },

            .Divide => |val| {
                return @divFloor(input, val);
            },

            .Replace => |pair| {
                const val1, const val2 = pair;

                var buf: [32]u8 = undefined;
                const str = try std.fmt.bufPrint(&buf, "{d}", .{input});

                std.mem.replaceScalar(
                    u8,
                    str,
                    std.fmt.digitToChar(val1, .lower),
                    std.fmt.digitToChar(val2, .lower),
                );

                return std.fmt.parseInt(u64, str, 10);
            },

            .Octal => {
                var buf: [32]u8 = undefined;
                const str = try std.fmt.bufPrint(&buf, "{o}", .{input});

                return std.fmt.parseInt(u64, str, 10);
            },
            .Backspace => {
                return @divFloor(input, 10);
            },
        }
    }
};

fn parseButtons(allocator: std.mem.Allocator, input: []const []const u8) !std.ArrayList(Button) {
    if (input.len != 1) return error.InvalidInput;

    var buttons: std.ArrayList(Button) = .empty;
    errdefer buttons.deinit(allocator);

    var it = std.mem.splitScalar(u8, input[0], ' ');

    while (it.next()) |data| {
        if (data[0] != '[' or data[data.len - 1] != ']') return error.InvalidInput;
        const button = data[1 .. data.len - 1];

        if (std.mem.eql(u8, button, "bksp")) {
            try buttons.append(allocator, Button{ .Backspace = {} });
        } else if (std.mem.eql(u8, button, "oct")) {
            try buttons.append(allocator, Button{ .Octal = {} });
        } else if (button[0] == '*') {
            try buttons.append(allocator, Button{ .Multiply = try std.fmt.parseInt(u8, button[1..], 10) });
        } else if (button[0] == '/') {
            try buttons.append(allocator, Button{ .Divide = try std.fmt.parseInt(u8, button[1..], 10) });
        } else if (std.mem.find(u8, button, "->")) |arrow| {
            try buttons.append(allocator, Button{
                .Replace = .{
                    try std.fmt.parseInt(u8, button[0..arrow], 10),
                    try std.fmt.parseInt(u8, button[arrow + 2 ..], 10),
                },
            });
        } else {
            try buttons.append(allocator, Button{ .Append = try std.fmt.parseInt(u8, button, 10) });
        }
    }

    return buttons;
}

fn process(results: *HashSet(u64), b1: Button, b2: ?Button, b3: ?Button) !void {
    var result: u64 = 0;

    result = try b1.apply(result);
    if (b2) |v2| {
        result = try v2.apply(result);

        if (b3) |v3| {
            result = try v3.apply(result);
        }
    }

    if (!results.contains(result)) {
        try results.put(result);
    }
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var buttons = try parseButtons(allocator, input);
    defer buttons.deinit(allocator);
    const button_count = buttons.items.len;

    var numbers = HashSet(u64).init(allocator);
    defer numbers.deinit();

    for (0..button_count) |i| {
        try process(&numbers, buttons.items[i], null, null);

        for (0..button_count) |j| {
            try process(&numbers, buttons.items[i], buttons.items[j], null);

            for (0..button_count) |k| {
                try process(&numbers, buttons.items[i], buttons.items[j], buttons.items[k]);
            }
        }
    }

    var sum: u64 = 0;
    var it = numbers.iterator();
    while (it.next()) |field| {
        sum += field.*;
    }

    return sum;
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var buttons = try parseButtons(allocator, input);
    defer buttons.deinit(allocator);

    const Option = struct { u64, Button };

    var numbers = HashSet(u64).init(allocator);
    defer numbers.deinit();

    var options: std.Deque(Option) = .empty;
    defer options.deinit(allocator);

    for (buttons.items) |button| {
        try options.pushBack(allocator, Option{ 0, button });
    }

    while (options.popFront()) |option| {
        const current_val, const current_button = option;

        const new_val = try current_button.apply(current_val);

        if (new_val > 9999 or numbers.contains(new_val)) continue;
        try numbers.put(new_val);

        for (buttons.items) |button| {
            try options.pushBack(allocator, Option{ new_val, button });
        }
    }

    var sum: u64 = 0;
    var it = numbers.iterator();
    while (it.next()) |field| {
        sum += field.*;
    }

    return sum;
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

test "test buttons" {
    try std.testing.expectEqual(@as(u64, 3), try (Button{ .Append = 3 }).apply(0));
    try std.testing.expectEqual(@as(u64, 33), try (Button{ .Append = 3 }).apply(3));

    try std.testing.expectEqual(@as(u64, 0), try (Button{ .Multiply = 11 }).apply(0));
    try std.testing.expectEqual(@as(u64, 1353), try (Button{ .Multiply = 11 }).apply(123));

    try std.testing.expectEqual(@as(u64, 16), try (Button{ .Divide = 7 }).apply(118));
    try std.testing.expectEqual(@as(u64, 2), try (Button{ .Divide = 7 }).apply(16));

    try std.testing.expectEqual(@as(u64, 808), try (Button{ .Replace = .{ 1, 8 } }).apply(101));
    try std.testing.expectEqual(@as(u64, 8), try (Button{ .Replace = .{ 0, 8 } }).apply(0));

    try std.testing.expectEqual(@as(u64, 173), try (Button{ .Octal = {} }).apply(123));
    try std.testing.expectEqual(@as(u64, 255), try (Button{ .Octal = {} }).apply(173));

    try std.testing.expectEqual(@as(u64, 2), try (Button{ .Backspace = {} }).apply(26));
    try std.testing.expectEqual(@as(u64, 0), try (Button{ .Backspace = {} }).apply(2));
    try std.testing.expectEqual(@as(u64, 0), try (Button{ .Backspace = {} }).apply(0));
}

test "solve part 1 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "[9] [*9] [/2] [1->9] [oct] [bksp]",
    };

    try std.testing.expectEqual(@as(u64, 4268), try solvePart1(allocator, &test_input));
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "[9] [*9] [/2] [1->9] [oct] [bksp]",
    };

    try std.testing.expectEqual(@as(u64, 35332647), try solvePart2(allocator, &test_input));
}
