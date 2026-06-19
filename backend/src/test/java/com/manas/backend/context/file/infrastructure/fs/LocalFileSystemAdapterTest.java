package com.manas.backend.context.file.infrastructure.fs;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import com.manas.backend.common.exception.ResourceNotFoundException;
import com.manas.backend.context.file.application.port.in.FileListSort;
import com.manas.backend.context.file.domain.DirectoryListing;
import com.manas.backend.context.file.domain.FileContent;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

class LocalFileSystemAdapterTest {

    @TempDir
    Path tempDir;

    @TempDir
    Path outsideDir;

    private LocalFileSystemAdapter adapter;
    private UUID userId;

    @BeforeEach
    void setUp() {
        adapter = new LocalFileSystemAdapter(tempDir.toString());
        userId = UUID.randomUUID();
    }

    @AfterEach
    void tearDown() throws IOException {
        // Clean up is mostly handled by @TempDir, but ensure stream closure if needed
    }

    @Test
    @DisplayName("Should retrieve existing file")
    void shouldRetrieveExistingFile() throws IOException {
        // Given
        String fileName = "test.txt";
        String content = "Hello World";
        Path file = tempDir.resolve(fileName);
        Files.writeString(file, content);

        // When
        FileContent result = adapter.retrieve("/" + fileName, userId);

        // Then
        assertNotNull(result);
        assertEquals(fileName, result.fileName());
        assertEquals(content.length(), result.size());
        assertEquals("text/plain", result.contentType());

        String resultContent = new String(result.inputStream().readAllBytes(), StandardCharsets.UTF_8);
        assertEquals(content, resultContent);
    }

    @Test
    @DisplayName("Should throw exception if file does not exist")
    void shouldThrowIfFileDoesNotExist() {
        assertThrows(ResourceNotFoundException.class, () ->
                adapter.retrieve("/non-existent.txt", userId)
        );
    }

    @Test
    @DisplayName("Should throw exception if path is a directory")
    void shouldThrowIfPathIsDirectory() throws IOException {
        // Given
        String dirName = "subdir";
        Files.createDirectory(tempDir.resolve(dirName));

        // When/Then
        assertThrows(IllegalArgumentException.class, () ->
                adapter.retrieve("/" + dirName, userId)
        );
    }

    @Test
    @DisplayName("Should prevent path traversal")
    void shouldPreventPathTraversal() {
        assertThrows(SecurityException.class, () ->
                adapter.retrieve("/../outside.txt", userId)
        );
    }

    @Test
    @DisplayName("Should list storage root")
    void shouldListStorageRoot() throws IOException {
        Files.writeString(tempDir.resolve("normal.txt"), "ok");

        DirectoryListing result = adapter.listDirectory("/", userId, 0, 10, FileListSort.NAME_ASC);

        assertEquals("/", result.currentPath());
        assertEquals(List.of("normal.txt"), result.items().stream().map(node -> node.name()).toList());
    }

    @Test
    @DisplayName("Should reject symlinked file retrieval")
    void shouldRejectSymlinkedFileRetrieval() throws IOException {
        Path outsideFile = outsideFile("secret.txt", "outside secret");
        createSymbolicLinkOrSkip(tempDir.resolve("link.txt"), outsideFile);

        assertThrows(SecurityException.class, () -> adapter.retrieve("/link.txt", userId));
    }

    @Test
    @DisplayName("Should reject retrieval through symlinked parent")
    void shouldRejectRetrievalThroughSymlinkedParent() throws IOException {
        outsideFile("secret.txt", "outside secret");
        createSymbolicLinkOrSkip(tempDir.resolve("linked-parent"), outsideDir);

        assertThrows(SecurityException.class, () -> adapter.retrieve("/linked-parent/secret.txt", userId));
    }

    @Test
    @DisplayName("Should reject save through symlinked parent")
    void shouldRejectSaveThroughSymlinkedParent() throws IOException {
        createSymbolicLinkOrSkip(tempDir.resolve("linked-parent"), outsideDir);

        assertThrows(SecurityException.class, () -> adapter.save(
                stream("payload"),
                "/linked-parent/new.txt",
                "payload".length(),
                userId
        ));
        assertFalse(Files.exists(outsideDir.resolve("new.txt")));
    }

    @Test
    @DisplayName("Should reject save over symlinked leaf")
    void shouldRejectSaveOverSymlinkedLeaf() throws IOException {
        Path outsideFile = outsideFile("secret.txt", "outside secret");
        createSymbolicLinkOrSkip(tempDir.resolve("link.txt"), outsideFile);

        assertThrows(SecurityException.class, () -> adapter.save(
                stream("payload"),
                "/link.txt",
                "payload".length(),
                userId
        ));
        assertEquals("outside secret", Files.readString(outsideFile));
    }

    @Test
    @DisplayName("Should save into missing normal parent directories")
    void shouldSaveIntoMissingNormalParentDirectories() throws IOException {
        adapter.save(stream("payload"), "/missing/parent/file.txt", "payload".length(), userId);

        assertEquals("payload", Files.readString(tempDir.resolve("missing/parent/file.txt")));
    }

    @Test
    @DisplayName("Should reject create directory through symlinked parent")
    void shouldRejectCreateDirectoryThroughSymlinkedParent() throws IOException {
        createSymbolicLinkOrSkip(tempDir.resolve("linked-parent"), outsideDir);

        assertThrows(SecurityException.class, () ->
                adapter.createDirectory("/linked-parent/new-directory", userId)
        );
        assertFalse(Files.exists(outsideDir.resolve("new-directory")));
    }

    @Test
    @DisplayName("Should create missing normal parent directories")
    void shouldCreateMissingNormalParentDirectories() {
        adapter.createDirectory("/missing/parent/new-directory", userId);

        assertTrue(Files.isDirectory(tempDir.resolve("missing/parent/new-directory")));
    }

    @Test
    @DisplayName("Should reject listing symlinked directory")
    void shouldRejectListingSymlinkedDirectory() throws IOException {
        createSymbolicLinkOrSkip(tempDir.resolve("linked-directory"), outsideDir);

        assertThrows(SecurityException.class, () ->
                adapter.listDirectory("/linked-directory", userId, 0, 10, FileListSort.NAME_ASC)
        );
    }

    @Test
    @DisplayName("Should skip symlink entries for every list sort")
    void shouldSkipSymlinkEntriesForEveryListSort() throws IOException {
        Files.writeString(tempDir.resolve("normal.txt"), "ok");
        Path outsideFile = outsideFile("secret.txt", "outside secret");
        createSymbolicLinkOrSkip(tempDir.resolve("outside-link.txt"), outsideFile);

        for (FileListSort sort : FileListSort.values()) {
            DirectoryListing listing = adapter.listDirectory("/", userId, 0, 10, sort);
            assertEquals(List.of("normal.txt"), listing.items().stream().map(node -> node.name()).toList());
        }
    }

    @Test
    @DisplayName("Should reject moving symlinked source file")
    void shouldRejectMovingSymlinkedSourceFile() throws IOException {
        Path outsideFile = outsideFile("secret.txt", "outside secret");
        Path link = tempDir.resolve("link.txt");
        createSymbolicLinkOrSkip(link, outsideFile);

        assertThrows(SecurityException.class, () -> adapter.move("/link.txt", "/moved.txt", userId));
        assertTrue(Files.exists(link, LinkOption.NOFOLLOW_LINKS));
        assertEquals("outside secret", Files.readString(outsideFile));
    }

    @Test
    @DisplayName("Should reject moving source through symlinked parent")
    void shouldRejectMovingSourceThroughSymlinkedParent() throws IOException {
        outsideFile("secret.txt", "outside secret");
        createSymbolicLinkOrSkip(tempDir.resolve("linked-parent"), outsideDir);

        assertThrows(SecurityException.class, () ->
                adapter.move("/linked-parent/secret.txt", "/moved.txt", userId)
        );
    }

    @Test
    @DisplayName("Should reject moving into symlinked destination parent")
    void shouldRejectMovingIntoSymlinkedDestinationParent() throws IOException {
        Path source = tempDir.resolve("source.txt");
        Files.writeString(source, "source");
        createSymbolicLinkOrSkip(tempDir.resolve("linked-parent"), outsideDir);

        assertThrows(SecurityException.class, () ->
                adapter.move("/source.txt", "/linked-parent/moved.txt", userId)
        );
        assertTrue(Files.exists(source));
        assertFalse(Files.exists(outsideDir.resolve("moved.txt")));
    }

    @Test
    @DisplayName("Should move into missing normal destination parent")
    void shouldMoveIntoMissingNormalDestinationParent() throws IOException {
        Files.writeString(tempDir.resolve("source.txt"), "source");

        adapter.move("/source.txt", "/missing/parent/moved.txt", userId);

        assertFalse(Files.exists(tempDir.resolve("source.txt")));
        assertEquals("source", Files.readString(tempDir.resolve("missing/parent/moved.txt")));
    }

    @Test
    @DisplayName("Should reject deleting symlinked target")
    void shouldRejectDeletingSymlinkedTarget() throws IOException {
        Path outsideFile = outsideFile("secret.txt", "outside secret");
        Path link = tempDir.resolve("link.txt");
        createSymbolicLinkOrSkip(link, outsideFile);

        assertThrows(SecurityException.class, () -> adapter.delete("/link.txt", userId));
        assertTrue(Files.exists(link, LinkOption.NOFOLLOW_LINKS));
        assertEquals("outside secret", Files.readString(outsideFile));
    }

    @Test
    @DisplayName("Should reject deleting through symlinked parent")
    void shouldRejectDeletingThroughSymlinkedParent() throws IOException {
        Path outsideFile = outsideFile("secret.txt", "outside secret");
        createSymbolicLinkOrSkip(tempDir.resolve("linked-parent"), outsideDir);

        assertThrows(SecurityException.class, () -> adapter.delete("/linked-parent/secret.txt", userId));
        assertEquals("outside secret", Files.readString(outsideFile));
    }

    @Test
    @DisplayName("Should not follow symlinks for upload status helpers")
    void shouldNotFollowSymlinksForUploadStatusHelpers() throws IOException {
        Path outsideFile = outsideFile("secret.txt", "outside secret");
        createSymbolicLinkOrSkip(tempDir.resolve("link.txt"), outsideFile);

        assertFalse(adapter.exists("/link.txt", userId));
        assertThrows(SecurityException.class, () -> adapter.getFileSize("/link.txt", userId));
    }

    private Path outsideFile(String name, String content) throws IOException {
        Path file = outsideDir.resolve(name);
        Files.writeString(file, content);
        return file;
    }

    private ByteArrayInputStream stream(String content) {
        return new ByteArrayInputStream(content.getBytes(StandardCharsets.UTF_8));
    }

    private void createSymbolicLinkOrSkip(Path link, Path target) throws IOException {
        try {
            Files.createSymbolicLink(link, target);
        } catch (UnsupportedOperationException e) {
            assumeTrue(false, "Symbolic links are not supported on this filesystem");
        } catch (IOException e) {
            assumeTrue(false, "Symbolic links are not available: " + e.getMessage());
        }
    }

}
