namespace CSharpStyleCheck.Tests.Support;

/// <summary>Wrappers for fragments: the first line of a fragment stays the first line of the file, so numbers match.</summary>
internal static class SampleSource
{
    public static string BuildClassSource(string members)
    {
        return $"class Sample {{ {members}\n}}";
    }

    public static string BuildMethodSource(string body)
    {
        return BuildClassSource($"async ValueTask Run() {{ {body}\n}}");
    }
}
