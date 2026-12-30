namespace CSharpStyleCheck.Reporting;

/// <summary>One finding: file, line (from 1), rule and message.</summary>
internal sealed record class Finding
{
    public required string Path { get; init; }
    public required int Line { get; init; }
    public required string Rule { get; init; }
    public required string Message { get; init; }
}
