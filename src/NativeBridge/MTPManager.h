// src/NativeBridge/MTPManager.h
#ifndef MTP_MANAGER_H
#define MTP_MANAGER_H

#include <stdint.h>
#include <stdbool.h>

#define MTP_MAX_STR_LEN 256
#define MTP_MAX_PATH_LEN 512

typedef struct {
    uint32_t id;
    uint64_t max_capacity;
    uint64_t free_space;
    char description[MTP_MAX_STR_LEN];
} CStorageInfo;

typedef struct {
    uint32_t id;
    uint32_t parent_id;
    uint32_t storage_id;
    uint64_t size;
    uint64_t modification_time; // Epoch timestamp
    bool is_directory;
    char name[MTP_MAX_PATH_LEN];
} CFileInfo;

// Progress callback: return 0 to continue, non-zero to cancel/abort transfer
typedef int (*CProgressCallback)(uint64_t sent, uint64_t total, void *user_data);

// Init & Lifecycle
void mtp_init(void);
bool mtp_connect_device(void);
void mtp_disconnect_device(void);
bool mtp_is_connected(void);

// Device Info
bool mtp_get_device_details(char *name, char *model, char *manufacturer, char *serial, char *version);

// Storage Listing
int mtp_get_storages(CStorageInfo *storages, int max_storages);

// Directory Listing
int mtp_list_directory(uint32_t storage_id, uint32_t parent_id, CFileInfo *files, int max_files);

// File Operations
bool mtp_download_file(uint32_t file_id, const char *local_path, CProgressCallback callback, void *user_data);
bool mtp_upload_file(const char *local_path, const char *filename, uint32_t parent_id, uint32_t storage_id, CProgressCallback callback, void *user_data);
bool mtp_delete_object(uint32_t object_id);
uint32_t mtp_create_folder(const char *name, uint32_t parent_id, uint32_t storage_id);
bool mtp_rename_object(uint32_t object_id, const char *new_name);

#endif // MTP_MANAGER_H
