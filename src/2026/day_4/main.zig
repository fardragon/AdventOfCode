const std = @import("std");
const common_input = @import("common").input;

const Color = enum(u8) {
    Red = 0,
    Orange = 1,
    Yellow = 2,
    Green = 3,
    Blue = 4,
    Violet = 5,
    Unknown = 6,
};

const Barcode = std.ArrayList(Color);

fn pasreBarcodes(allocator: std.mem.Allocator, input: []const []const u8) !std.ArrayList(Barcode) {
    var barcodes: std.ArrayList(Barcode) = .empty;
    errdefer {
        for (barcodes.items) |*b| {
            b.deinit(allocator);
        }
        barcodes.deinit(allocator);
    }

    try barcodes.ensureTotalCapacity(allocator, input.len);

    for (input) |line| {
        var barcode: Barcode = .empty;
        errdefer barcode.deinit(allocator);

        try barcode.ensureTotalCapacity(allocator, line.len);
        for (line) |c| {
            switch (c) {
                'r' => barcode.appendAssumeCapacity(Color.Red),
                'o' => barcode.appendAssumeCapacity(Color.Orange),
                'y' => barcode.appendAssumeCapacity(Color.Yellow),
                'g' => barcode.appendAssumeCapacity(Color.Green),
                'b' => barcode.appendAssumeCapacity(Color.Blue),
                'v' => barcode.appendAssumeCapacity(Color.Violet),
                '?' => barcode.appendAssumeCapacity(Color.Unknown),
                else => return error.InvalidInput,
            }
        }

        barcodes.appendAssumeCapacity(barcode);
    }

    return barcodes;
}

fn isPrintable(code: []const Color, instruction_length: usize) bool {
    for (0..instruction_length) |i| {
        var match = Color.Unknown;
        var j = i;
        while (j < code.len) : (j += instruction_length) {
            if (code[j] == .Unknown) {
                continue;
            } else if (match == .Unknown) {
                match = code[j];
            } else if (match != code[j]) {
                return false;
            }
        }
    }
    return true;
}

fn solvePart1(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var barcodes = try pasreBarcodes(allocator, input);
    defer {
        for (barcodes.items) |*b| {
            b.deinit(allocator);
        }
        barcodes.deinit(allocator);
    }

    var cost: u64 = 0;

    for (barcodes.items) |barcode| {
        var printed = false;

        for (1..barcode.items.len + 1) |current_cost| {
            if (isPrintable(barcode.items, current_cost)) {
                cost += current_cost;
                printed = true;
                break;
            }
        }
        std.debug.assert(printed);
    }

    return cost;
}

fn solvePart2(allocator: std.mem.Allocator, input: []const []const u8) !u64 {
    var barcodes = try pasreBarcodes(allocator, input);
    defer {
        for (barcodes.items) |*b| {
            b.deinit(allocator);
        }
        barcodes.deinit(allocator);
    }

    var combined: Barcode = .empty;

    defer combined.deinit(allocator);

    for (barcodes.items) |barcode| {
        try combined.appendSlice(allocator, barcode.items);
    }

    for (1..combined.items.len + 1) |current_cost| {
        if (isPrintable(combined.items, current_cost)) {
            return current_cost;
        }
    }

    return error.NoSolution;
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
        "rgbrgbrgbr",
    };

    const test_input_2 = [_][]const u8{
        "?rv",
    };

    const test_input_3 = [_][]const u8{
        "o??v???y",
    };

    const test_input_4 = [_][]const u8{
        "??bg?v??",
    };

    const test_input_5 = [_][]const u8{
        "??b?????",
    };

    const test_input_6 = [_][]const u8{
        "???",
    };

    try std.testing.expectEqual(@as(u64, 3), try solvePart1(allocator, &test_input_1));
    try std.testing.expectEqual(@as(u64, 2), try solvePart1(allocator, &test_input_2));
    try std.testing.expectEqual(@as(u64, 5), try solvePart1(allocator, &test_input_3));
    try std.testing.expectEqual(@as(u64, 4), try solvePart1(allocator, &test_input_4));
    try std.testing.expectEqual(@as(u64, 1), try solvePart1(allocator, &test_input_5));
    try std.testing.expectEqual(@as(u64, 1), try solvePart1(allocator, &test_input_6));
}

test "solve part 2 test" {
    const allocator = std.testing.allocator;
    const test_input = [_][]const u8{
        "rro??",
        "?g",
        "?g???",
        "??r?????",
        "??g?",
        "??",
        "yy?v?o",
        "???v",
        "b?g??",
        "?y??v?or",
        "????r?o",
        "??",
        "?????",
        "?r??v?r",
    };

    try std.testing.expectEqual(@as(u64, 16), try solvePart2(allocator, &test_input));
}
