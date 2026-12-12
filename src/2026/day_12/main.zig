const std = @import("std");
const common = @import("common");
const common_input = common.input;
const Direction = common.Direction;

const Grid = common.grid.Grid(u8);

const Room = struct {
    name: u8,
    recursive: Grid,
    mundane: Grid,

    fn deinit(self: *@This(), allocator: std.mem.Allocator) void {
        self.recursive.data.deinit(allocator);
        self.mundane.data.deinit(allocator);
    }
};

fn parseInput(allocator: std.mem.Allocator, input: []const []const u8) !std.ArrayList(Room) {
    var rooms: std.ArrayList(Room) = .empty;
    errdefer {
        for (rooms.items) |*room| {
            room.deinit(allocator);
        }
        rooms.deinit(allocator);
    }

    var it: usize = 0;
    while (it < input.len) {
        std.debug.assert(std.mem.startsWith(u8, input[it], "Room \""));
        const name = input[it][6];

        it += 1;
        std.debug.assert(input[it].len == 0);
        it += 1;

        var recursive_data: Grid.Container = .empty;
        errdefer recursive_data.deinit(allocator);

        var recursive_width: usize = 0;
        var recursive_height: usize = 0;

        {
            if (recursive_width == 0) {
                recursive_width = input[it].len;
            }

            while (input[it].len > 0) {
                std.debug.assert(input[it].len == recursive_width);
                try recursive_data.appendSlice(allocator, input[it]);
                recursive_height += 1;
                it += 1;
            }
        }

        std.debug.assert(input[it].len == 0);
        it += 1;

        var mundane_data: Grid.Container = .empty;
        errdefer mundane_data.deinit(allocator);

        var mundane_width: usize = 0;
        var mundane_height: usize = 0;

        {
            if (mundane_width == 0) {
                mundane_width = input[it].len;
            }

            while (it < input.len and input[it].len > 0) {
                std.debug.assert(input[it].len == mundane_width);
                try mundane_data.appendSlice(allocator, input[it]);
                mundane_height += 1;
                it += 1;
            }

            it += 2;
        }

        std.debug.assert(recursive_width == mundane_width);
        std.debug.assert(recursive_height == mundane_height);
        std.debug.assert(recursive_width == mundane_width);

        try rooms.append(allocator, Room{
            .name = name,
            .recursive = .{
                .data = recursive_data,
                .width = recursive_width,
                .height = recursive_height,
            },
            .mundane = .{
                .data = mundane_data,
                .width = mundane_width,
                .height = mundane_height,
            },
        });
    }

    return rooms;
}

const Point = struct {
    x: usize,
    y: usize,
};

const Path = struct {
    to: usize,
    distance: u64,
};

const Endpoint = struct {
    point: Point,
    paths: []Path,
};

const Graph = struct {
    endpoints: []Endpoint,
};

const GraphNode = struct {
    point: Point,
    edges: std.ArrayList(Path),
};

const PointContext = struct {
    pub fn hash(_: @This(), point: Point) u64 {
        var hasher = std.hash.Wyhash.init(0);
        hasher.update(std.mem.asBytes(&point.x));
        hasher.update(std.mem.asBytes(&point.y));
        return hasher.final();
    }

    pub fn eql(_: @This(), a: Point, b: Point) bool {
        return a.x == b.x and a.y == b.y;
    }
};

const NodeMap = std.HashMap(Point, usize, PointContext, std.hash_map.default_max_load_percentage);

const QueueEntry = struct {
    node: usize,
    distance: u64,

    fn compare(_: void, a: QueueEntry, b: QueueEntry) std.math.Order {
        return std.math.order(a.distance, b.distance);
    }
};

fn addNode(
    allocator: std.mem.Allocator,
    nodes: *std.ArrayList(GraphNode),
    node_map: *NodeMap,
    point: Point,
) !void {
    const result = try node_map.getOrPut(point);
    if (result.found_existing) return;

    const index = nodes.items.len;
    try nodes.append(allocator, .{ .point = point, .edges = .empty });
    result.value_ptr.* = index;
}

fn addEdge(allocator: std.mem.Allocator, nodes: *std.ArrayList(GraphNode), from: usize, to: usize, distance: u64) !void {
    try nodes.items[from].edges.append(allocator, .{ .to = to, .distance = distance });
}

fn onEdge(point: Point, size: usize) bool {
    return point.x == 0 or point.y == 0 or point.x == size - 1 or point.y == size - 1;
}

fn connectAdjacent(allocator: std.mem.Allocator, nodes: *std.ArrayList(GraphNode), node_map: *const NodeMap) !void {
    for (0..nodes.items.len) |index| {
        const point = nodes.items[index].point;
        const x: isize = @intCast(point.x);
        const y: isize = @intCast(point.y);

        for (Direction.all()) |direction| {
            const dx, const dy = direction.toOffset();
            const next_x = x + dx;
            const next_y = y + dy;
            if (next_x < 0 or next_y < 0) continue;

            if (node_map.get(.{
                .x = @intCast(next_x),
                .y = @intCast(next_y),
            })) |next| {
                try addEdge(allocator, nodes, index, next, 1);
            }
        }
    }
}

fn shortestPaths(allocator: std.mem.Allocator, nodes: []const GraphNode, size: usize) !Graph {
    var starts: std.ArrayList(usize) = .empty;
    for (nodes, 0..) |node, index| {
        if (onEdge(node.point, size)) try starts.append(allocator, index);
    }

    const endpoints = try allocator.alloc(Endpoint, starts.items.len);
    for (starts.items, 0..) |node_index, endpoint_index| {
        endpoints[endpoint_index] = .{ .point = nodes[node_index].point, .paths = &.{} };
    }

    for (starts.items, 0..) |start, endpoint_index| {
        const distances = try allocator.alloc(u64, nodes.len);
        defer allocator.free(distances);
        @memset(distances, std.math.maxInt(u64));
        distances[start] = 0;

        var queue: std.PriorityQueue(QueueEntry, void, QueueEntry.compare) = .empty;
        defer queue.deinit(allocator);
        try queue.push(allocator, .{ .node = start, .distance = 0 });

        while (queue.pop()) |current| {
            if (current.distance != distances[current.node]) continue;

            for (nodes[current.node].edges.items) |edge| {
                const next_distance = current.distance + edge.distance;
                if (next_distance >= distances[edge.to]) continue;

                distances[edge.to] = next_distance;
                try queue.push(allocator, .{ .node = edge.to, .distance = next_distance });
            }
        }

        var paths: std.ArrayList(Path) = .empty;
        for (starts.items, 0..) |target, target_index| {
            if (target_index == endpoint_index or distances[target] == std.math.maxInt(u64)) continue;
            try paths.append(allocator, .{ .to = target_index, .distance = distances[target] });
        }
        endpoints[endpoint_index].paths = try paths.toOwnedSlice(allocator);
    }

    return .{ .endpoints = endpoints };
}

fn findRoom(rooms: []const Room, name: u8) !usize {
    for (rooms, 0..) |room, index| {
        if (room.name == name) return index;
    }
    return error.InvalidRoom;
}

fn buildBaseGraph(allocator: std.mem.Allocator, room: *const Room, size: usize) !Graph {
    if (room.mundane.width != size or room.mundane.height != size) return error.InvalidInput;

    var nodes: std.ArrayList(GraphNode) = .empty;
    var node_map = NodeMap.init(allocator);
    for (room.mundane.data.items, 0..) |tile, index| {
        if (tile == '#') continue;
        const x, const y = try room.mundane.mapToXY(@intCast(index));
        try addNode(allocator, &nodes, &node_map, .{
            .x = @intCast(x),
            .y = @intCast(y),
        });
    }

    try connectAdjacent(allocator, &nodes, &node_map);
    return shortestPaths(allocator, nodes.items, size);
}

fn translate(point: Point, offset_x: usize, offset_y: usize) Point {
    return .{ .x = point.x + offset_x, .y = point.y + offset_y };
}

fn buildRecursiveGraph(
    allocator: std.mem.Allocator,
    rooms: []const Room,
    room_index: usize,
    depth: usize,
    size: usize,
    levels: usize,
    cache: []?Graph,
) !Graph {
    const cache_index = room_index * levels + depth;
    if (cache[cache_index]) |graph| return graph;

    const room = &rooms[room_index];
    if (depth == 0) {
        const graph = try buildBaseGraph(allocator, room, size);
        cache[cache_index] = graph;
        return graph;
    }

    var scale: usize = 1;
    for (0..depth) |_| scale *= size;
    const dimension = scale * size;

    var nodes: std.ArrayList(GraphNode) = .empty;
    var node_map = NodeMap.init(allocator);

    for (room.recursive.data.items, 0..) |child_name, index| {
        const x, const y = try room.recursive.mapToXY(@intCast(index));
        const child_index = try findRoom(rooms, child_name);
        const child_graph = try buildRecursiveGraph(allocator, rooms, child_index, depth - 1, size, levels, cache);
        const offset_x = scale * @as(usize, @intCast(x));
        const offset_y = scale * @as(usize, @intCast(y));

        for (child_graph.endpoints) |endpoint| {
            if (endpoint.paths.len == 0) continue;
            try addNode(allocator, &nodes, &node_map, translate(endpoint.point, offset_x, offset_y));
        }

        for (child_graph.endpoints) |endpoint| {
            if (endpoint.paths.len == 0) continue;
            const from = node_map.get(translate(endpoint.point, offset_x, offset_y)).?;
            for (endpoint.paths) |path| {
                const target = child_graph.endpoints[path.to];
                const to = node_map.get(translate(target.point, offset_x, offset_y)).?;
                try addEdge(allocator, &nodes, from, to, path.distance);
            }
        }
    }

    try connectAdjacent(allocator, &nodes, &node_map);
    const graph = try shortestPaths(allocator, nodes.items, dimension);
    cache[cache_index] = graph;
    return graph;
}

fn solve(allocator: std.mem.Allocator, input: []const []const u8, target_room: u8, depth: usize) !u64 {
    var rooms = try parseInput(allocator, input);
    defer {
        for (rooms.items) |*room| {
            room.deinit(allocator);
        }
        rooms.deinit(allocator);
    }

    const size = rooms.items[0].recursive.width;
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const temporary_allocator = arena.allocator();

    const levels = depth + 1;
    const cache = try temporary_allocator.alloc(?Graph, rooms.items.len * levels);
    @memset(cache, null);

    const target_index = try findRoom(rooms.items, target_room);
    const graph = try buildRecursiveGraph(
        temporary_allocator,
        rooms.items,
        target_index,
        depth,
        size,
        levels,
        cache,
    );

    var rightmost: usize = 1;
    for (0..depth + 1) |_| rightmost *= size;
    rightmost -= 1;

    var result: u64 = std.math.maxInt(u64);
    for (graph.endpoints) |endpoint| {
        if (endpoint.point.x != 0) continue;
        for (endpoint.paths) |path| {
            if (graph.endpoints[path.to].point.x != rightmost) continue;
            result = @min(result, path.distance);
        }
    }

    if (result == std.math.maxInt(u64)) return error.NoSolution;
    return result;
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

    std.debug.print("Solution: {d}\n", .{try solve(allocator, input.items, 'T', 9)});
}

const test_input = [_][]const u8{
    "Room \"T\":",
    "",
    "92tt9",
    "2929t",
    "TTt2T",
    "ttt29",
    "99t9t",
    "",
    "##.##",
    "##..#",
    "..#..",
    "#...#",
    "##.##",
    "",
    "",
    "Room \"t\":",
    "",
    "t9tt9",
    "9t2tt",
    "t9t9t",
    "tt22t",
    "9tt29",
    "",
    "##.##",
    "##..#",
    "..#..",
    "#..##",
    "##.##",
    "",
    "",
    "Room \"9\":",
    "",
    "92229",
    "ttt9t",
    "t2ttt",
    "t9t29",
    "9tt9t",
    "",
    "##.##",
    "###.#",
    "..#..",
    "#.###",
    "##.##",
    "",
    "",
    "Room \"2\":",
    "",
    "92299",
    "222t2",
    "222t2",
    "9t222",
    "29229",
    "",
    "##.##",
    "#..##",
    "..#..",
    "##..#",
    "##.##",
};

test "solve part 1 test" {
    const allocator = std.testing.allocator;
    const result = try solve(allocator, &test_input, 'T', 9);

    try std.testing.expectEqual(@as(u64, 19472200), result);
}
