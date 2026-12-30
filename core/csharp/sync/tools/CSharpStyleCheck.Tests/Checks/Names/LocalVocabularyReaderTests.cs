using Xunit;
using CSharpStyleCheck.Checks.Names;
using CSharpStyleCheck.Tests.Support;

namespace CSharpStyleCheck.Tests.Checks.Names;

public sealed class LocalVocabularyReaderTests
{
    [Fact(DisplayName = "Файлу немає — словник порожній і без помилки")]
    public void Read_ReturnsEmpty_WhenFileIsMissing()
    {
        using TempWorkspace workspace = new();

        LocalVocabulary vocabulary = LocalVocabularyReader.Read(workspace.Root);

        Assert.Empty(vocabulary.Verbs);
        Assert.Empty(vocabulary.HandlerMethods);
        Assert.Null(vocabulary.Error);
    }

    [Fact(DisplayName = "Дієслова й контракти читаються через пробіл і з рядків, коментарі пропускаються")]
    public void Read_ParsesVerbsAndHandlerMethods()
    {
        using TempWorkspace workspace = new();
        workspace.WriteFile(LocalVocabularyReader.RelativePath, "# склад\nship pack  # відвантаження\n\nIToolHandler.HandleAsync\n");

        LocalVocabulary vocabulary = LocalVocabularyReader.Read(workspace.Root);

        string[] expectedVerbs = ["ship", "pack"];
        string[] expectedMethods = ["IToolHandler.HandleAsync"];
        Assert.Equal(expectedVerbs, vocabulary.Verbs);
        Assert.Equal(expectedMethods, vocabulary.HandlerMethods);
        Assert.Null(vocabulary.Error);
    }

    [Theory(DisplayName = "Незрозуміле слово — помилка з назвою файлу, а не мовчазний пропуск")]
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
