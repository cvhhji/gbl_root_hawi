/*
 * Copyright (c) 2026, contributors to the canoe ABL tree.
 * SPDX-License-Identifier: BSD-3-Clause
 */
#include "SuperFbMenu.h"
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/MemoryAllocationLib.h>
#include <Guid/FileInfo.h>

CONST CHAR8 *gSfbStoreModuleTag = "HawiStore";

STATIC EFI_STATUS
SfbFileStore (IN UINTN Slot, IN OUT CHAR8 *Record, IN BOOLEAN Write)
{
  EFI_HANDLE *Volumes = NULL;
  UINTN Count = 0;
  UINTN Index;
  EFI_STATUS Status;
  EFI_FILE_PROTOCOL *SettingsRoot = NULL;
  EFI_FILE_PROTOCOL *File = NULL;
  UINT64 InfoBuffer[64];
  UINTN InfoBytes = sizeof (InfoBuffer);
  UINTN Bytes;

  Status = SfbLocateVolumes (&Volumes, &Count);
  if (EFI_ERROR (Status)) return Status;
  for (Index = 0; Index < Count; Index++) {
    EFI_FILE_PROTOCOL *Root = NULL;
    CHAR8 Marker[10];
    if (!SfbIsSettingsVolume (Volumes[Index]) ||
        EFI_ERROR (SfbOpenVolumeRoot (Volumes[Index], &Root))) continue;
    Status = Root->Open (Root, &File, L"\\STORE.ID", EFI_FILE_MODE_READ, 0);
    Bytes = sizeof (Marker);
    if (!EFI_ERROR (Status) && File != NULL) {
      Status = File->Read (File, &Bytes, Marker);
      File->Close (File);
      File = NULL;
      if (!EFI_ERROR (Status) && Bytes == sizeof (Marker) &&
          CompareMem (Marker, "HAWISTORE1", sizeof (Marker)) == 0) {
        if (SettingsRoot != NULL) {
          Root->Close (Root);
          SettingsRoot->Close (SettingsRoot);
          FreePool (Volumes);
          return EFI_VOLUME_CORRUPTED;
        }
        SettingsRoot = Root;
        Root = NULL;
      }
    }
    if (Root != NULL) Root->Close (Root);
  }
  FreePool (Volumes);
  if (SettingsRoot == NULL) return EFI_NOT_FOUND;
  Status = SettingsRoot->Open (SettingsRoot, &File, L"\\SETTINGS.BIN",
                               EFI_FILE_MODE_READ | (Write ? EFI_FILE_MODE_WRITE : 0), 0);
  SettingsRoot->Close (SettingsRoot);
  if (EFI_ERROR (Status) || File == NULL) return EFI_ERROR (Status) ? Status : EFI_DEVICE_ERROR;
  Status = File->GetInfo (File, &gEfiFileInfoGuid, &InfoBytes, InfoBuffer);
  if (!EFI_ERROR (Status) &&
      ((EFI_FILE_INFO *)InfoBuffer)->FileSize != SFB_STORE_SLOT_BYTES * SFB_STORE_SLOTS)
    Status = EFI_VOLUME_CORRUPTED;
  if (!EFI_ERROR (Status)) Status = File->SetPosition (File, Slot * SFB_STORE_SLOT_BYTES);
  Bytes = SFB_STORE_SLOT_BYTES;
  if (!EFI_ERROR (Status)) {
    Status = Write ? File->Write (File, &Bytes, Record) : File->Read (File, &Bytes, Record);
    if (!EFI_ERROR (Status) && Bytes != SFB_STORE_SLOT_BYTES) Status = EFI_DEVICE_ERROR;
  }
  if (!EFI_ERROR (Status) && Write) Status = File->Flush (File);
  File->Close (File);
  return Status;
}

EFI_STATUS
SfbStoreRead (IN UINTN Slot, OUT CHAR8 *Out, IN UINTN OutBytes)
{
  CHAR8 Record[SFB_STORE_SLOT_BYTES];
  UINTN Index;
  EFI_STATUS Status;
  if (Slot >= SFB_STORE_SLOTS || Out == NULL || OutBytes == 0) return EFI_INVALID_PARAMETER;
  Out[0] = '\0';
  Status = SfbFileStore (Slot, Record, FALSE);
  if (EFI_ERROR (Status)) return Status;
  for (Index = 0; Index < SFB_STORE_SLOT_BYTES && Index < OutBytes - 1; Index++) {
    CHAR8 Ch = Record[Index];
    if (Ch == '\0' || Ch == '\r' || Ch == '\n') break;
    if (Ch < 0x20 || (UINT8)Ch > 0x7e) { Index = 0; break; }
    Out[Index] = Ch;
  }
  Out[Index] = '\0';
  return EFI_SUCCESS;
}

EFI_STATUS
SfbStoreWrite (IN UINTN Slot, IN CONST CHAR8 *Text)
{
  CHAR8 Record[SFB_STORE_SLOT_BYTES];
  UINTN Length;
  if (Slot >= SFB_STORE_SLOTS || Text == NULL) return EFI_INVALID_PARAMETER;
  Length = AsciiStrLen (Text);
  if (Length >= sizeof (Record)) return EFI_BAD_BUFFER_SIZE;
  ZeroMem (Record, sizeof (Record));
  CopyMem (Record, Text, Length);
  return SfbFileStore (Slot, Record, TRUE);
}
