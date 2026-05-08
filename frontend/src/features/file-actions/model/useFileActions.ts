import { useMutation, useQueryClient } from '@tanstack/react-query';
import type { QueryKey } from '@tanstack/react-query';
import { fileApi } from '@/entities/file/api/fileApi';
import type { DirectoryListing } from '@/entities/file/model/types';
import { useNotificationStore } from '@/shared/model/useNotificationStore';
import { useTaskCenterStore } from '@/shared/model/useTaskCenterStore';
import { queryKeys } from '@/shared/model/queryKeys';
import { debugUploadLog } from '@/shared/debug/debugFlags';

type FilesSnapshot = Array<[QueryKey, DirectoryListing | undefined]>;

const getErrorMessage = (error: unknown, fallback: string) =>
  error instanceof Error ? error.message : fallback;

export const useFileActions = () => {
  const queryClient = useQueryClient();
  const showNotification = useNotificationStore((state) => state.showNotification);
  const startTask = useTaskCenterStore((s) => s.startTask);
  const completeTask = useTaskCenterStore((s) => s.completeTask);
  const failTask = useTaskCenterStore((s) => s.failTask);

  const deleteFilesMutation = useMutation({
    mutationFn: async (paths: string[]) => {
      const taskId = startTask({ type: 'file.delete', count: paths.length });
      try {
        const result = await fileApi.deleteFiles(paths);
        completeTask(taskId);
        return { result, taskId, paths };
      } catch (e: unknown) {
        failTask(taskId, getErrorMessage(e, 'Delete failed'));
        throw e;
      }
    },
    onMutate: async (paths) => {
      await queryClient.cancelQueries({ queryKey: queryKeys.files(), exact: false });
      const snapshots: FilesSnapshot = queryClient.getQueriesData<DirectoryListing>({
        queryKey: queryKeys.files(),
        exact: false,
      });

      snapshots.forEach(([key, data]) => {
        if (!data?.items) return;
        queryClient.setQueryData<DirectoryListing>(key, {
          ...data,
          items: data.items.filter((item) => !paths.includes(item.path)),
        });
      });

      return { snapshots };
    },
    onError: (_err, _vars, context) => {
      context?.snapshots?.forEach(([key, data]) => queryClient.setQueryData(key, data));
    },
    onSuccess: (payload) => {
      queryClient.invalidateQueries({ queryKey: queryKeys.files(), exact: false });
      const failedCount = payload.result.failed.length;
      if (failedCount > 0) {
        showNotification(`Delete completed with ${failedCount} failure(s)`, 'error');
      } else {
        showNotification('Files deleted successfully', 'success');
      }
    },
  });

  const uploadFileMutation = useMutation({
    mutationFn: async ({ file, directory }: { file: File; directory: string }) => {
      const taskId = startTask({ type: 'file.upload', fileName: file.name });
      debugUploadLog('action:upload:start', {
        directory,
        name: file.name,
        size: file.size,
        type: file.type,
      });
      try {
        const result = await fileApi.uploadFile(file, directory);
        completeTask(taskId);
        debugUploadLog('action:upload:success', { directory, name: file.name });
        return result;
      } catch (e: unknown) {
        const message = getErrorMessage(e, 'Upload failed');
        failTask(taskId, message);
        debugUploadLog('action:upload:error', {
          directory,
          name: file.name,
          message,
        });
        throw e;
      }
    },
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: queryKeys.files(), exact: false });
      showNotification('File uploaded successfully', 'success');
    },
  });

  const createDirectoryMutation = useMutation({
    mutationFn: async ({ parentPath, name }: { parentPath: string; name: string }) => {
      const taskId = startTask({ type: 'file.mkdir', fileName: name });
      try {
        const result = await fileApi.createDirectory(parentPath, name);
        completeTask(taskId);
        return result;
      } catch (e: unknown) {
        failTask(taskId, getErrorMessage(e, 'Create folder failed'));
        throw e;
      }
    },
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: queryKeys.files(), exact: false });
      showNotification('Folder created successfully', 'success');
    },
  });

  const moveFilesBatchMutation = useMutation({
    mutationFn: async (moves: Array<{ sourcePath: string; destinationPath: string }>) => {
      const taskId = startTask(`Move ${moves.length} item(s)`);
      let successCount = 0;
      const failures: Array<{ sourcePath: string; reason: string }> = [];

      for (const move of moves) {
        try {
          await fileApi.moveFile(move.sourcePath, move.destinationPath);
          successCount += 1;
        } catch (e: unknown) {
          failures.push({ sourcePath: move.sourcePath, reason: getErrorMessage(e, 'Move failed') });
        }
      }

      if (failures.length > 0) {
        failTask(taskId, `${failures.length} failed`);
      } else {
        completeTask(taskId);
      }

      return { successCount, failures, total: moves.length };
    },
    onSuccess: ({ successCount, failures, total }) => {
      queryClient.invalidateQueries({ queryKey: queryKeys.files(), exact: false });
      if (failures.length > 0) {
        showNotification(`Moved ${successCount}/${total}. ${failures.length} failed`, 'error');
      } else {
        showNotification(`Moved ${successCount} item(s) successfully`, 'success');
      }
    },
  });

  const moveFileMutation = useMutation({
    mutationFn: async ({
      sourcePath,
      destinationPath,
    }: {
      sourcePath: string;
      destinationPath: string;
    }) => {
      const taskId = startTask({ type: 'file.move', sourcePath, destinationPath });
      try {
        const result = await fileApi.moveFile(sourcePath, destinationPath);
        completeTask(taskId);
        return { result, sourcePath, destinationPath };
      } catch (e: unknown) {
        failTask(taskId, getErrorMessage(e, 'Move failed'));
        throw e;
      }
    },
    onMutate: async ({ sourcePath, destinationPath }) => {
      await queryClient.cancelQueries({ queryKey: queryKeys.files(), exact: false });
      const snapshots: FilesSnapshot = queryClient.getQueriesData<DirectoryListing>({
        queryKey: queryKeys.files(),
        exact: false,
      });

      snapshots.forEach(([key, data]) => {
        if (!data?.items) return;
        queryClient.setQueryData<DirectoryListing>(key, {
          ...data,
          items: data.items.map((item) =>
            item.path === sourcePath
              ? {
                  ...item,
                  path: destinationPath,
                  name: destinationPath.split('/').pop() ?? item.name,
                }
              : item
          ),
        });
      });

      return { snapshots };
    },
    onError: (_err, _vars, context) => {
      context?.snapshots?.forEach(([key, data]) => queryClient.setQueryData(key, data));
    },
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: queryKeys.files(), exact: false });
      showNotification('Files moved successfully', 'success');
    },
  });

  return {
    deleteFiles: deleteFilesMutation.mutateAsync,
    isDeleting: deleteFilesMutation.isPending,
    uploadFile: uploadFileMutation.mutateAsync,
    isUploading: uploadFileMutation.isPending,
    createDirectory: createDirectoryMutation.mutateAsync,
    isCreatingDirectory: createDirectoryMutation.isPending,
    moveFile: moveFileMutation.mutateAsync,
    moveFilesBatch: moveFilesBatchMutation.mutateAsync,
    isMoving: moveFileMutation.isPending || moveFilesBatchMutation.isPending,
  };
};
