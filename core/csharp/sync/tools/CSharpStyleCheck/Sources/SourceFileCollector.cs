namespace CSharpStyleCheck.Sources;

/// <summary>Expands files and folders into a sorted list of `.cs`; skips `bin`, `obj` and `Migrations`.</summary>
internal static class SourceFileCollector
{
    private const string SourcePattern = "*.cs";

    private static readonly char[] PathSeparators = [Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar];

    private static readonly string[] SkippedDirectories = ["bin", "obj", "Migrations"];

    public static IReadOnlyList<string> Collect(IEnumerable<string> paths)
    {
        IEnumerable<string> files = paths.SelectMany(ExpandPath).Select(Path.GetFullPath);
        List<string> distinct = [.. files.Distinct(StringComparer.OrdinalIgnoreCase)];
        distinct.Sort(StringComparer.Ordinal);
        return distinct;
    }

    private static IEnumerable<string> ExpandPath(string path)
    {
        if (File.Exists(path))
        {
            return [path];
        }

        IEnumerable<string> found = Directory.EnumerateFiles(path, SourcePattern, SearchOption.AllDirectories);
        return found.Where(file => IsIncluded(path, file));
    }

    private static bool IsIncluded(string root, string file)
    {
        string relative = Path.GetRelativePath(root, file);
        string[] directories = relative.Split(PathSeparators)[..^1];
        return directories.Intersect(SkippedDirectories).Any() is false;
    }
}
