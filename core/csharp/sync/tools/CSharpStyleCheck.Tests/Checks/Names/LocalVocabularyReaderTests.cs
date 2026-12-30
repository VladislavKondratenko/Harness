using Xunit;
using CSharpStyleCheck.Checks.Names;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks.Names;

public sealed class LocalVocabularyReaderTests
{
    [Fact(DisplayName = "No file — the vocabulary is empty and there is no error")]
    public void Read_ReturnsEmpty_WhenFileIsMissing()
    {
        using TempWorkspace workspace = new();

        LocalVocabulary vocabulary = LocalVocabularyReader.Read(workspace.Root);

        Assert.Empty(vocabulary.Verbs);
        Assert.Empty(vocabulary.HandlerMethods);
        Assert.Null(vocabulary.Error);
    }

    [Fact(DisplayName = "Verbs and contracts are read across spaces and lines, comments are skipped")]
    public void Read_ParsesVerbsAndHandlerMethods()
    {
        using TempWorkspace workspace = new();
        workspace.WriteFile(LocalVocabularyReader.RelativePath, "# warehouse\nship pack  # shipping\n\nIToolHandler.HandleAsync\n");

        LocalVocabulary vocabulary = LocalVocabularyReader.Read(workspace.Root);

        string[] expectedVerbs = ["ship", "pack"];
        string[] expectedMethods = ["IToolHandler.HandleAsync"];
        Assert.Equal(expectedVerbs, vocabulary.Verbs);
        Assert.Equal(expectedMethods, vocabulary.HandlerMethods);
        Assert.Null(vocabulary.Error);
    }

    [Theory(DisplayName = "An unrecognized word is an error naming the file, not a silent skip")]
    [InlineData("ship,pack")]
    [InlineData("ToolHandler.HandleAsync")]
    public void Read_ReportsUnknownWord(string content)
    {
        using TempWorkspace workspace = new();
        workspace.WriteFile(LocalVocabularyReader.RelativePath, content);

        LocalVocabulary vocabulary = LocalVocabularyReader.Read(workspace.Root);

        Assert.Contains(content, vocabulary.Error);
        Assert.StartsWith(LocalVocabularyReader.RelativePath, vocabulary.Error);
    }
}
