// Copyright (C) 2021-2024 Chadwain Holness
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

const std = @import("std");
const Build = std.Build;
const Module = Build.Module;

const Config = struct {
    optimize: std.builtin.OptimizeMode,
    target: Build.ResolvedTarget,
};

pub fn build(b: *Build) void {
    const config = Config{
        .optimize = b.standardOptimizeOption(.{}),
        .target = b.standardTargetOptions(.{}),
    };

    const upstream_ncr = b.dependency("named_character_references", .{
        .target = config.target,
        .optimize = config.optimize,
    });
    const ncr = compatNamedCharacterReferences(b, upstream_ncr, config);

    const rem = b.addModule("rem", .{
        .root_source_file = b.path("rem.zig"),
        .target = config.target,
        .optimize = config.optimize,
        .imports = &.{
            .{ .name = "named_character_references", .module = ncr },
        },
    });

    addUnitTests(b, rem);
    addHtml5LibTokenizerTests(b, config, rem);
    addHtml5LibTreeConstructionTests(b, config, rem);
    addExample(b, config, rem);
}

fn addUnitTests(b: *Build, rem: *Module) void {
    const rem_unit_tests = b.addTest(.{
        .name = "rem-unit-tests",
        .root_module = rem,
    });
    b.installArtifact(rem_unit_tests);

    const step = b.step("test", "Run unit tests");
    step.dependOn(&b.addRunArtifact(rem_unit_tests).step);
}

fn addHtml5LibTokenizerTests(b: *Build, config: Config, rem: *Module) void {
    const html5lib_tokenizer_tests = b.addTest(.{
        .name = "html5lib-tokenizer-tests",
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/html5lib-test-tokenizer.zig"),
            .target = config.target,
            .optimize = config.optimize,
            .imports = &.{
                .{ .name = "rem", .module = rem },
            },
        }),
    });
    b.installArtifact(html5lib_tokenizer_tests);

    const step = b.step("test-tokenizer", "Run tokenizer tests from html5lib-tests");
    step.dependOn(&b.addRunArtifact(html5lib_tokenizer_tests).step);
}

fn addHtml5LibTreeConstructionTests(b: *Build, config: Config, rem: *Module) void {
    const html5lib_tree_construction_tests = b.addTest(.{
        .name = "html5lib-tree-construction-tests",
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/html5lib-test-tree-construction.zig"),
            .target = config.target,
            .optimize = config.optimize,
            .imports = &.{
                .{ .name = "rem", .module = rem },
            },
        }),
    });
    b.installArtifact(html5lib_tree_construction_tests);

    const step = b.step("test-tree-construction", "Run tree construction tests from html5lib-tests");
    step.dependOn(&b.addRunArtifact(html5lib_tree_construction_tests).step);
}

fn addExample(b: *Build, config: Config, rem: *Module) void {
    const example = b.addExecutable(.{
        .name = "example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("./example.zig"),
            .target = config.target,
            .optimize = config.optimize,
            .imports = &.{
                .{ .name = "rem", .module = rem },
            },
        }),
    });
    b.installArtifact(example);

    const step = b.step("example", "Run an example program");
    step.dependOn(&b.addRunArtifact(example).step);
}

fn compatNamedCharacterReferences(b: *Build, dep: *Build.Dependency, config: Config) *Module {
    const wf = b.addWriteFiles();
    const tool_src = wf.add("ncr_compat.zig",
        \\const std = @import("std");
        \\
        \\pub fn main(init: std.process.Init) !void {
        \\    const io = init.io;
        \\    const arena = init.arena.allocator();
        \\    const args = try init.minimal.args.toSlice(arena);
        \\    const cwd = std.Io.Dir.cwd();
        \\    var content = try cwd.readFileAlloc(io, args[1], arena, .limited(16 * 1024 * 1024));
        \\    if (std.mem.indexOf(u8, content, "builtin.mode == .Debug") != null) {
        \\        content = try std.mem.replaceOwned(u8, arena, content, "builtin.mode == .Debug", "builtin.mode == .debug");
        \\    }
        \\    const out_file = try cwd.createFile(io, args[2], .{});
        \\    defer out_file.close(io);
        \\    var out_buf: [8192]u8 = undefined;
        \\    var out_writer = out_file.writer(io, &out_buf);
        \\    try out_writer.interface.writeAll(content);
        \\    try out_writer.interface.flush();
        \\}
        \\
    );
    const tool = b.addExecutable(.{
        .name = "ncr_compat",
        .root_module = b.createModule(.{
            .root_source_file = tool_src,
            .target = b.graph.host,
            .optimize = .debug,
        }),
    });
    const run = b.addRunArtifact(tool);
    const upstream_mod = dep.module("named_character_references");
    run.addFileArg(upstream_mod.root_source_file.?);
    const patched = run.addOutputFileArg("named_character_references.zig");
    return b.createModule(.{
        .root_source_file = patched,
        .target = config.target,
        .optimize = config.optimize,
    });
}
