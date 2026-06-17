// src/NativeBridge/MTPManager.c
#include "MTPManager.h"
#include <libmtp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>

// Active MTP device handle
static LIBMTP_mtpdevice_t *active_device = NULL;

typedef struct {
    CProgressCallback swift_callback;
    void *swift_user_data;
} BridgeProgressData;

// Local C callback to wrap Swift's closure
static int c_progress_handler(uint64_t const sent, uint64_t const total, void const * const data) {
    if (data == NULL) return 0;
    BridgeProgressData *bdata = (BridgeProgressData *)data;
    if (bdata->swift_callback) {
        return bdata->swift_callback(sent, total, bdata->swift_user_data);
    }
    return 0;
}

void mtp_init(void) {
    LIBMTP_Init();
}

bool mtp_connect_device(void) {
    if (active_device != NULL) {
        mtp_disconnect_device();
    }
    active_device = LIBMTP_Get_First_Device();
    return active_device != NULL;
}

void mtp_disconnect_device(void) {
    if (active_device != NULL) {
        LIBMTP_Release_Device(active_device);
        active_device = NULL;
    }
}

bool mtp_is_connected(void) {
    return active_device != NULL;
}

bool mtp_get_device_details(char *name, char *model, char *manufacturer, char *serial, char *version) {
    if (active_device == NULL) return false;
    
    char *friendly = LIBMTP_Get_Friendlyname(active_device);
    char *m = LIBMTP_Get_Modelname(active_device);
    char *manu = LIBMTP_Get_Manufacturername(active_device);
    char *ser = LIBMTP_Get_Serialnumber(active_device);
    char *ver = LIBMTP_Get_Deviceversion(active_device);
    
    if (name) {
        strcpy(name, friendly ? friendly : (m ? m : "Android Device"));
    }
    if (model) {
        strcpy(model, m ? m : "Unknown Model");
    }
    if (manufacturer) {
        strcpy(manufacturer, manu ? manu : "Unknown Manufacturer");
    }
    if (serial) {
        strcpy(serial, ser ? ser : "00000000");
    }
    if (version) {
        strcpy(version, ver ? ver : "Unknown Android version");
    }
    
    if (friendly) free(friendly);
    if (m) free(m);
    if (manu) free(manu);
    if (ser) free(ser);
    if (ver) free(ver);
    
    return true;
}

int mtp_get_storages(CStorageInfo *storages, int max_storages) {
    if (active_device == NULL) return -1;
    
    // Refresh storage details
    LIBMTP_Get_Storage(active_device, LIBMTP_STORAGE_SORTBY_NOTSORTED);
    
    LIBMTP_devicestorage_t *s = active_device->storage;
    int count = 0;
    while (s != NULL && count < max_storages) {
        storages[count].id = s->id;
        storages[count].max_capacity = s->MaxCapacity;
        storages[count].free_space = s->FreeSpaceInBytes;
        
        const char *desc = s->StorageDescription ? s->StorageDescription : "Internal Storage";
        strncpy(storages[count].description, desc, MTP_MAX_STR_LEN - 1);
        storages[count].description[MTP_MAX_STR_LEN - 1] = '\0';
        
        count++;
        s = s->next;
    }
    
    return count;
}

int mtp_list_directory(uint32_t storage_id, uint32_t parent_id, CFileInfo *files, int max_files) {
    if (active_device == NULL) return -1;
    
    LIBMTP_file_t *filelist = LIBMTP_Get_Files_And_Folders(active_device, storage_id, parent_id);
    if (filelist == NULL) {
        // Double check error stack in case directory was empty or failed
        LIBMTP_Clear_Errorstack(active_device);
        return 0;
    }
    
    int count = 0;
    LIBMTP_file_t *curr = filelist;
    while (curr != NULL && count < max_files) {
        files[count].id = curr->item_id;
        files[count].parent_id = curr->parent_id;
        files[count].storage_id = curr->storage_id;
        files[count].size = curr->filesize;
        files[count].modification_time = (uint64_t)curr->modificationdate;
        files[count].is_directory = (curr->filetype == LIBMTP_FILETYPE_FOLDER);
        
        const char *fname = curr->filename ? curr->filename : "Unnamed";
        strncpy(files[count].name, fname, MTP_MAX_PATH_LEN - 1);
        files[count].name[MTP_MAX_PATH_LEN - 1] = '\0';
        
        count++;
        curr = curr->next;
    }
    
    LIBMTP_destroy_file_t(filelist);
    return count;
}

bool mtp_download_file(uint32_t file_id, const char *local_path, CProgressCallback callback, void *user_data) {
    if (active_device == NULL) return false;
    
    BridgeProgressData bdata = { callback, user_data };
    int res = LIBMTP_Get_File_To_File(active_device, file_id, local_path, c_progress_handler, &bdata);
    return (res == 0);
}

bool mtp_upload_file(const char *local_path, const char *filename, uint32_t parent_id, uint32_t storage_id, CProgressCallback callback, void *user_data) {
    if (active_device == NULL) return false;
    
    struct stat st;
    if (stat(local_path, &st) != 0) {
        return false;
    }
    
    LIBMTP_file_t *filedata = LIBMTP_new_file_t();
    if (filedata == NULL) return false;
    
    filedata->filename = strdup(filename);
    filedata->filesize = st.st_size;
    filedata->parent_id = parent_id;
    filedata->storage_id = storage_id;
    filedata->filetype = LIBMTP_FILETYPE_UNKNOWN;
    
    BridgeProgressData bdata = { callback, user_data };
    int res = LIBMTP_Send_File_From_File(active_device, local_path, filedata, c_progress_handler, &bdata);
    
    LIBMTP_destroy_file_t(filedata);
    return (res == 0);
}

bool mtp_delete_object(uint32_t object_id) {
    if (active_device == NULL) return false;
    
    int res = LIBMTP_Delete_Object(active_device, object_id);
    return (res == 0);
}

uint32_t mtp_create_folder(const char *name, uint32_t parent_id, uint32_t storage_id) {
    if (active_device == NULL) return 0;
    
    char *folder_name = strdup(name);
    uint32_t folder_id = LIBMTP_Create_Folder(active_device, folder_name, parent_id, storage_id);
    free(folder_name);
    return folder_id;
}

bool mtp_rename_object(uint32_t object_id, const char *new_name) {
    if (active_device == NULL) return false;
    
    int res = LIBMTP_Set_Object_Filename(active_device, object_id, (char *)new_name);
    return (res == 0);
}
