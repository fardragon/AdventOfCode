const std = @import("std");

pub fn readFileInput(allocator: std.mem.Allocator, io: std.Io, input_file_path: []const u8) !std.ArrayList([]u8) {
    var file = try std.Io.Dir.cwd().openFile(io, input_file_path, .{ .mode = .read_only });
    defer file.close(io);

    var buffer: [1024 * 128]u8 = undefined;
    var reader = file.reader(io, &buffer);

    var result = std.ArrayList([]u8).empty;
    errdefer {
        for (result.items) |item| {
            allocator.free(item);
        }
        result.deinit(allocator);
    }

    while (try reader.interface.takeDelimiter('\n')) |line| {
        const result_line = try allocator.dupe(u8, line);
        errdefer allocator.free(result_line);

        try result.append(allocator, result_line);
    }
    return result;
}
