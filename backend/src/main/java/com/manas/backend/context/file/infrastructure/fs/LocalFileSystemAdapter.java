package com.manas.backend.context.file.infrastructure.fs;

import com.manas.backend.common.exception.FileOperationException;
import com.manas.backend.common.exception.ResourceNotFoundException;
import com.manas.backend.context.file.application.port.in.FileListSort;
import com.manas.backend.context.file.application.port.out.FileStoragePort;
import com.manas.backend.context.file.domain.DirectoryListing;
import com.manas.backend.context.file.domain.FileContent;
import com.manas.backend.context.file.domain.FileNode;
import com.manas.backend.context.file.domain.PathNode;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.URLConnection;
import java.nio.channels.Channels;
import java.nio.file.FileAlreadyExistsException;
import java.nio.file.FileStore;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.NoSuchFileException;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardOpenOption;
import java.nio.file.attribute.BasicFileAttributes;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Stream;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Slf4j
@Component
public class LocalFileSystemAdapter implements FileStoragePort {

    private final Path rootPath;

    public LocalFileSystemAdapter(@Value("${app.storage.root}") String rootPathString) {
        Path configuredRoot = Paths.get(rootPathString).toAbsolutePath().normalize();
        try {
            Files.createDirectories(configuredRoot);
            this.rootPath = configuredRoot.toRealPath();
        } catch (IOException e) {
            throw new FileOperationException("Failed to initialize storage root", e);
        }
    }

    @Override
    public void delete(String pathString, UUID userId) {
        Path targetPath = resolveExistingTarget(pathString, "Path does not exist").path();

        try {
            // TODO: Handle recursive delete if it's a directory?
            // For now, standard delete (will fail if non-empty dir)
            Files.delete(targetPath);
            log.info("User {} deleted file: {}", userId, targetPath);
        } catch (IOException e) {
            log.error("Failed to delete path: {}", targetPath, e);
            throw new FileOperationException("Failed to delete file: " + e.getMessage(), e);
        }
    }

    @Override
    public void move(String sourcePathString, String destinationPathString, UUID userId) {
        Path sourcePath = resolveExistingTarget(sourcePathString, "Source path does not exist").path();
        Path destinationPath = resolveCreatableTarget(destinationPathString, "Destination path already exists");

        try {
            createAndValidateParent(destinationPath);

            Files.move(sourcePath, destinationPath);
            log.info("User {} moved file from {} to {}", userId, sourcePath, destinationPath);
        } catch (FileAlreadyExistsException e) {
            throw new IllegalArgumentException("Destination path already exists: " + destinationPath, e);
        } catch (IOException e) {
            log.error("Failed to move file from {} to {}", sourcePath, destinationPath, e);
            throw new FileOperationException("Failed to move file: " + e.getMessage(), e);
        }
    }

    @Override
    public void createDirectory(String pathString, UUID userId) {
        Path targetPath = resolveCreatableTarget(pathString, "Path already exists");

        try {
            validateCreatableParent(targetPath);
            Files.createDirectories(targetPath);
            ResolvedPath createdPath = resolveExistingTarget(pathString, "Path does not exist");
            if (!createdPath.attributes().isDirectory()) {
                throw new IllegalArgumentException("Path is not a directory: " + targetPath);
            }
            log.info("User {} created directory: {}", userId, targetPath);
        } catch (SecurityException | IllegalArgumentException e) {
            throw e;
        } catch (IOException e) {
            log.error("Failed to create directory: {}", targetPath, e);
            throw new FileOperationException("Failed to create directory", e);
        }
    }

    @Override
    public void save(InputStream content, String pathString, long size, UUID userId) {
        Path targetPath = resolveCreatableTarget(pathString, "File already exists");

        try {
            createAndValidateParent(targetPath);
            try (OutputStream outputStream = Files.newOutputStream(
                    targetPath,
                    StandardOpenOption.CREATE_NEW,
                    StandardOpenOption.WRITE,
                    LinkOption.NOFOLLOW_LINKS
            )) {
                content.transferTo(outputStream);
            }
            log.info("User {} uploaded file: {} (Size: {})", userId, targetPath, size);
        } catch (FileAlreadyExistsException e) {
            throw new IllegalArgumentException("File already exists: " + targetPath, e);
        } catch (IOException e) {
            log.error("Failed to upload file to: {}", targetPath, e);
            throw new FileOperationException("Failed to upload file", e);
        }
    }

    @Override
    public FileContent retrieve(String pathString, UUID userId) {
        ResolvedPath resolvedPath = resolveExistingTarget(pathString, "File does not exist");
        Path targetPath = resolvedPath.path();
        BasicFileAttributes attrs = resolvedPath.attributes();

        if (attrs.isDirectory()) {
            throw new IllegalArgumentException("Path is a directory: " + targetPath);
        }

        try {
            String fileName = targetPath.getFileName().toString();
            String contentType = URLConnection.guessContentTypeFromName(fileName);
            if (contentType == null) {
                contentType = "application/octet-stream";
            }
            long size = attrs.size();
            InputStream inputStream = Channels.newInputStream(Files.newByteChannel(
                    targetPath,
                    StandardOpenOption.READ,
                    LinkOption.NOFOLLOW_LINKS
            ));

            log.info("User {} downloading file: {}", userId, targetPath);

            return new FileContent(fileName, contentType, size, inputStream);
        } catch (IOException e) {
            log.error("Failed to retrieve file: {}", targetPath, e);
            throw new FileOperationException("Failed to retrieve file content", e);
        }
    }

    @Override
    public DirectoryListing listDirectory(String pathString, UUID userId, int offset, int limit, FileListSort sort) {
        var targetPath = resolveAndValidate(pathString);

        int safeLimit = Math.max(1, limit);

        if (sort == FileListSort.NAME_ASC || sort == FileListSort.NAME_DESC) {
            return listDirectoryByNameSort(targetPath, offset, safeLimit, sort);
        }

        if (sort == FileListSort.MODIFIED_ASC || sort == FileListSort.MODIFIED_DESC) {
            return listDirectoryByModifiedSort(targetPath, offset, safeLimit, sort);
        }

        var allItems = fetchFileNodes(targetPath, sort);
        int totalCount = allItems.size();
        int safeOffset = Math.min(Math.max(0, offset), totalCount);
        int endExclusive = Math.min(safeOffset + safeLimit, totalCount);

        var pagedItems = allItems.subList(safeOffset, endExclusive);
        var breadcrumbs = generateBreadcrumbs(targetPath);
        String logicalPath = toLogicalPath(targetPath);

        return new DirectoryListing(
                logicalPath,
                breadcrumbs,
                pagedItems,
                totalCount,
                safeOffset,
                safeLimit
        );
    }

    private Path resolveLexicalTarget(String pathString) {
        if (pathString == null || pathString.isBlank()) {
            return rootPath;
        }

        // Treat all paths as relative to rootPath.
        // If pathString starts with "/", strip it to prevent Path.resolve() from treating it as absolute.
        String relativePath = pathString.startsWith("/") ? pathString.substring(1) : pathString;

        Path targetPath = rootPath.resolve(relativePath).toAbsolutePath().normalize();

        if (!targetPath.startsWith(rootPath)) {
            log.warn("Security alert: Path traversal attempt to '{}'", targetPath);
            throw new SecurityException("Access denied: Path is outside the allowed storage root.");
        }
        return targetPath;
    }

    private ResolvedPath resolveExistingTarget(String pathString, String missingMessage) {
        Path targetPath = resolveLexicalTarget(pathString);
        BasicFileAttributes attrs = validateExistingPath(targetPath, missingMessage);
        return new ResolvedPath(targetPath, attrs);
    }

    private Path resolveCreatableTarget(String pathString, String existingMessage) {
        Path targetPath = resolveLexicalTarget(pathString);

        if (targetPath.equals(rootPath)) {
            throw new IllegalArgumentException(existingMessage + ": " + targetPath);
        }

        validateCreatableParent(targetPath);

        if (existsNoFollow(targetPath)) {
            BasicFileAttributes attrs = readRequiredNoFollowAttributes(targetPath, existingMessage);
            rejectIfSymlink(targetPath, attrs);
            throw new IllegalArgumentException(existingMessage + ": " + targetPath);
        }

        return targetPath;
    }

    private BasicFileAttributes validateExistingPath(Path targetPath, String missingMessage) {
        if (targetPath.equals(rootPath)) {
            return readRequiredNoFollowAttributes(targetPath, missingMessage);
        }

        Path current = rootPath;
        BasicFileAttributes attrs = null;

        for (Path name : rootPath.relativize(targetPath)) {
            current = current.resolve(name);
            attrs = readRequiredNoFollowAttributes(current, missingMessage);
            rejectIfSymlink(current, attrs);

            if (!current.equals(targetPath) && !attrs.isDirectory()) {
                throw new IllegalArgumentException("Path parent is not a directory: " + current);
            }
        }

        return attrs;
    }

    private void validateCreatableParent(Path targetPath) {
        Path parent = targetPath.getParent();
        if (parent == null || !parent.startsWith(rootPath)) {
            log.warn("Security alert: Invalid parent outside root for '{}'", targetPath);
            throw new SecurityException("Access denied: Path is outside the allowed storage root.");
        }

        if (parent.equals(rootPath)) {
            return;
        }

        Path current = rootPath;
        for (Path name : rootPath.relativize(parent)) {
            current = current.resolve(name);
            BasicFileAttributes attrs;
            try {
                attrs = readNoFollowAttributes(current);
            } catch (NoSuchFileException e) {
                return;
            } catch (IOException e) {
                log.error("Failed to validate storage path parent: {}", current, e);
                throw new FileOperationException("Failed to validate storage path", e);
            }

            rejectIfSymlink(current, attrs);
            if (!attrs.isDirectory()) {
                throw new IllegalArgumentException("Path parent is not a directory: " + current);
            }
        }
    }

    private void createAndValidateParent(Path targetPath) throws IOException {
        Path parent = targetPath.getParent();
        if (parent != null) {
            validateCreatableParent(targetPath);
            Files.createDirectories(parent);
            BasicFileAttributes attrs = validateExistingPath(parent, "Path does not exist");
            if (!attrs.isDirectory()) {
                throw new IllegalArgumentException("Path parent is not a directory: " + parent);
            }
        }
    }

    private BasicFileAttributes readRequiredNoFollowAttributes(Path path, String missingMessage) {
        try {
            return readNoFollowAttributes(path);
        } catch (NoSuchFileException e) {
            throw new ResourceNotFoundException(missingMessage + ": " + path);
        } catch (IOException e) {
            log.error("Failed to read file metadata: {}", path, e);
            throw new FileOperationException("Failed to read file metadata", e);
        }
    }

    private BasicFileAttributes readNoFollowAttributes(Path path) throws IOException {
        return Files.readAttributes(path, BasicFileAttributes.class, LinkOption.NOFOLLOW_LINKS);
    }

    private boolean existsNoFollow(Path path) {
        return Files.exists(path, LinkOption.NOFOLLOW_LINKS);
    }

    private void rejectIfSymlink(Path path, BasicFileAttributes attrs) {
        if (attrs.isSymbolicLink()) {
            log.warn("Security alert: Symlink access attempt to '{}'", path);
            throw new SecurityException("Access denied: Path contains a symbolic link.");
        }
    }

    private Path resolveAndValidate(String pathString) {
        ResolvedPath resolvedPath = resolveExistingTarget(pathString, "Path does not exist");
        Path targetPath = resolvedPath.path();
        BasicFileAttributes attrs = resolvedPath.attributes();

        if (!attrs.isDirectory()) {
            throw new IllegalArgumentException("Path is not a directory: " + targetPath);
        }

        return targetPath;
    }

    private List<FileNode> fetchFileNodes(Path directory, FileListSort sort) {
        try (Stream<Path> stream = Files.list(directory)) {
            return stream
                    .map(this::toFileNodeWithAttrs)
                    .flatMap(Stream::ofNullable)
                    .sorted(comparatorBySort(sort))
                    .toList();
        } catch (IOException e) {
            log.error("Failed to list directory: {}", directory, e);
            throw new FileOperationException("Failed to list directory content", e);
        }
    }

    private DirectoryListing listDirectoryByNameSort(Path targetPath, int offset, int limit, FileListSort sort) {
        var entries = fetchEntriesSortedByName(targetPath, sort);
        int totalCount = entries.size();
        int safeOffset = Math.min(Math.max(0, offset), totalCount);
        int endExclusive = Math.min(safeOffset + limit, totalCount);

        var pagedItems = entries.subList(safeOffset, endExclusive).stream()
                .map(entry -> toFileNodeWithAttrs(entry.path()))
                .flatMap(Stream::ofNullable)
                .toList();

        return new DirectoryListing(
                toLogicalPath(targetPath),
                generateBreadcrumbs(targetPath),
                pagedItems,
                totalCount,
                safeOffset,
                limit
        );
    }

    private DirectoryListing listDirectoryByModifiedSort(Path targetPath, int offset, int limit, FileListSort sort) {
        var entries = fetchEntriesWithModified(targetPath, sort);
        int totalCount = entries.size();
        int safeOffset = Math.min(Math.max(0, offset), totalCount);
        int endExclusive = Math.min(safeOffset + limit, totalCount);

        var pagedItems = entries.subList(safeOffset, endExclusive).stream()
                .map(entry -> toFileNodeWithAttrs(entry.path()))
                .flatMap(Stream::ofNullable)
                .toList();

        return new DirectoryListing(
                toLogicalPath(targetPath),
                generateBreadcrumbs(targetPath),
                pagedItems,
                totalCount,
                safeOffset,
                limit
        );
    }

    private static final Set<String> DEFAULT_SYSTEM_EXCLUDES = Set.of(
            ".Spotlight-V100",
            ".fseventsd",
            ".Trashes",
            ".TemporaryItems",
            ".DocumentRevisions-V100",
            ".VolumeIcon.icns"
    );

    private static final Set<String> ROOT_VOLUME_EXCLUDES = Set.of(
            "Macintosh HD",
            "Macintosh HD - Data"
    );

    private boolean shouldExcludeByDefault(Path path) {
        String name = path.getFileName() == null ? "" : path.getFileName().toString();

        if (DEFAULT_SYSTEM_EXCLUDES.contains(name)) {
            return true;
        }

        Path parent = path.getParent();
        if (parent != null && parent.equals(rootPath) && ROOT_VOLUME_EXCLUDES.contains(name)) {
            return true;
        }

        return false;
    }

    private List<PathEntry> fetchEntriesSortedByName(Path directory, FileListSort sort) {
        try (Stream<Path> stream = Files.list(directory)) {
            Comparator<String> nameComparator = sort == FileListSort.NAME_DESC
                    ? Comparator.reverseOrder()
                    : Comparator.naturalOrder();

            Comparator<PathEntry> comparator = Comparator.comparing(PathEntry::isDirectory).reversed()
                    .thenComparing(entry -> entry.path().getFileName().toString(), nameComparator);

            return stream
                    .filter(p -> !shouldExcludeByDefault(p))
                    .map(this::toPathEntry)
                    .flatMap(Stream::ofNullable)
                    .sorted(comparator)
                    .toList();
        } catch (IOException e) {
            log.error("Failed to list directory: {}", directory, e);
            throw new FileOperationException("Failed to list directory content", e);
        }
    }

    private List<PathEntry> fetchEntriesWithModified(Path directory, FileListSort sort) {
        try (Stream<Path> stream = Files.list(directory)) {
            Comparator<PathEntry> comparator = Comparator.comparing(PathEntry::isDirectory).reversed()
                    .thenComparing(PathEntry::lastModified,
                            sort == FileListSort.MODIFIED_DESC ? Comparator.reverseOrder() : Comparator.naturalOrder());

            return stream
                    .filter(p -> !shouldExcludeByDefault(p))
                    .map(this::toPathEntryWithModified)
                    .flatMap(Stream::ofNullable)
                    .sorted(comparator)
                    .toList();
        } catch (IOException e) {
            log.error("Failed to list directory: {}", directory, e);
            throw new FileOperationException("Failed to list directory content", e);
        }
    }

    private PathEntry toPathEntry(Path path) {
        try {
            var attrs = readNoFollowAttributes(path);
            if (attrs.isSymbolicLink()) {
                log.warn("Skipping symbolic link '{}' in directory listing", path);
                return null;
            }
            return new PathEntry(path, attrs.isDirectory(), null);
        } catch (Exception e) {
            log.warn("Skipping path '{}' due to metadata read error: {}", path, e.getMessage());
            return null;
        }
    }

    private PathEntry toPathEntryWithModified(Path path) {
        try {
            var attrs = readNoFollowAttributes(path);
            if (attrs.isSymbolicLink()) {
                log.warn("Skipping symbolic link '{}' in directory listing", path);
                return null;
            }
            return new PathEntry(path, attrs.isDirectory(), attrs.lastModifiedTime().toInstant());
        } catch (Exception e) {
            log.warn("Skipping path '{}' due to metadata read error: {}", path, e.getMessage());
            return null;
        }
    }

    private FileNode toFileNodeWithAttrs(Path path) {
        try {
            var attrs = readNoFollowAttributes(path);
            if (attrs.isSymbolicLink()) {
                log.warn("Skipping symbolic link '{}' in directory listing", path);
                return null;
            }
            return new FileNode(
                    path.getFileName().toString(),
                    toLogicalPath(path),
                    attrs.isDirectory(),
                    attrs.size(),
                    attrs.lastModifiedTime().toInstant(),
                    "system"
            );
        } catch (IOException e) {
            log.warn("Skipping file '{}' due to read error: {}", path, e.getMessage());
            return null;
        }
    }

    private String toLogicalPath(Path path) {
        if (path.equals(rootPath)) {
            return "/";
        }
        // Create path relative to root, formatted as /path/to/file
        return "/" + rootPath.relativize(path);
    }

    private Comparator<FileNode> comparatorBySort(FileListSort sort) {
        Comparator<FileNode> base = Comparator.comparing(FileNode::isDirectory).reversed();

        return switch (sort) {
            case NAME_DESC -> base.thenComparing(FileNode::name, Comparator.reverseOrder());
            case MODIFIED_DESC -> base.thenComparing(FileNode::lastModified, Comparator.reverseOrder());
            case MODIFIED_ASC -> base.thenComparing(FileNode::lastModified);
            case NAME_ASC -> base.thenComparing(FileNode::name);
        };
    }

    private List<PathNode> generateBreadcrumbs(Path targetPath) {
        var breadcrumbs = new ArrayList<PathNode>();
        var current = targetPath;

        // Walk up the tree until root
        while (current != null && current.startsWith(rootPath)) {
            String name = current.equals(rootPath) ? "Root" : current.getFileName().toString();
            breadcrumbs.add(new PathNode(name, toLogicalPath(current)));

            if (current.equals(rootPath)) break;
            current = current.getParent();
        }

        Collections.reverse(breadcrumbs);
        return breadcrumbs;
    }

    @Override
    public boolean exists(String pathString, UUID userId) {
        Path targetPath = resolveLexicalTarget(pathString);
        try {
            validateExistingPath(targetPath, "Path does not exist");
            return true;
        } catch (ResourceNotFoundException | SecurityException e) {
            return false;
        }
    }

    @Override
    public long getFileSize(String pathString, UUID userId) {
        ResolvedPath resolvedPath = resolveExistingTarget(pathString, "File does not exist");
        Path targetPath = resolvedPath.path();
        BasicFileAttributes attrs = resolvedPath.attributes();

        if (attrs.isDirectory()) {
            throw new IllegalArgumentException("Path is a directory: " + targetPath);
        }

        return attrs.size();
    }

    private record ResolvedPath(Path path, BasicFileAttributes attributes) {
    }

    private record PathEntry(Path path, boolean isDirectory, Instant lastModified) {
    }

    @Override
    public long getAvailableDiskSpace() {
        try {
            FileStore fileStore = Files.getFileStore(rootPath);
            return fileStore.getUsableSpace();
        } catch (IOException e) {
            log.error("Failed to get available disk space for root path: {}", rootPath, e);
            throw new FileOperationException("Failed to check disk space", e);
        }
    }
}
