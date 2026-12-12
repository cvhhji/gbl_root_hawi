/* Copyright (c) 2026, contributors to the canoe ABL tree.
 * SPDX-License-Identifier: BSD-3-Clause */
#include "SuperFbMenu.h"
#include <Library/SfbConfigStore.h>
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>

CONST CHAR8 *gSfbStoreModuleTag = "SettingsFileStore";

STATIC EFI_STATUS
SfbFileStore (IN UINTN Slot, IN OUT CHAR8 *Record, IN BOOLEAN Write)
{
  EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *Fs = NULL;
  EFI_FILE_PROTOCOL *Root = NULL;
  EFI_FILE_PROTOCOL *File = NULL;
  EFI_STATUS Status;
  EFI_STATUS CloseStatus;
  CHAR8 Marker[11];
  CHAR8 Verified[SFB_STORE_SLOT_BYTES];
  UINTN Bytes = sizeof (Marker);
  UINT64 Size = 0;

  Status = SfbConfigStoreGetFs (&Fs, NULL);
  if (EFI_ERROR (Status)) {
    Status = SfbConfigStoreMount ();
    if (!EFI_ERROR (Status)) Status = SfbConfigStoreGetFs (&Fs, NULL);
  }
  if (EFI_ERROR (Status) || Fs == NULL) return EFI_ERROR (Status) ? Status : EFI_NOT_FOUND;
  Status = Fs->OpenVolume (Fs, &Root);
  if (EFI_ERROR (Status) || Root == NULL) return EFI_ERROR (Status) ? Status : EFI_DEVICE_ERROR;
  Status = Root->Open (Root, &File, L"\\STORE.ID", EFI_FILE_MODE_READ, 0);
  if (!EFI_ERROR (Status) && File != NULL) {
    Status = File->Read (File, &Bytes, Marker);
    CloseStatus = File->Close (File);
    File = NULL;
    if (!EFI_ERROR (Status)) Status = CloseStatus;
    if (!EFI_ERROR (Status) && (Bytes != 10 || CompareMem (Marker, "HAWISTORE1", 10) != 0))
      Status = EFI_VOLUME_CORRUPTED;
  } else if (!EFI_ERROR (Status)) Status = EFI_DEVICE_ERROR;
  if (!EFI_ERROR (Status))
    Status = Root->Open (Root, &File, L"\\SETTINGS.BIN",
                         EFI_FILE_MODE_READ | (Write ? EFI_FILE_MODE_WRITE : 0), 0);
  Root->Close (Root);
  if (EFI_ERROR (Status) || File == NULL) return EFI_ERROR (Status) ? Status : EFI_DEVICE_ERROR;
  Status = File->SetPosition (File, MAX_UINT64);
  if (!EFI_ERROR (Status)) Status = File->GetPosition (File, &Size);
  if (!EFI_ERROR (Status) && Size != SFB_STORE_SLOT_BYTES * SFB_STORE_SLOTS)
    Status = EFI_VOLUME_CORRUPTED;
  if (!EFI_ERROR (Status)) Status = File->SetPosition (File, Slot * SFB_STORE_SLOT_BYTES);
  Bytes = SFB_STORE_SLOT_BYTES;
  if (!EFI_ERROR (Status)) {
    Status = Write ? File->Write (File, &Bytes, Record) : File->Read (File, &Bytes, Record);
    if (!EFI_ERROR (Status) && Bytes != SFB_STORE_SLOT_BYTES) Status = EFI_DEVICE_ERROR;
  }
  if (!EFI_ERROR (Status) && Write) {
    Status = File->Flush (File);
    if (!EFI_ERROR (Status)) Status = File->SetPosition (File, Slot * SFB_STORE_SLOT_BYTES);
    Bytes = sizeof (Verified);
    if (!EFI_ERROR (Status)) Status = File->Read (File, &Bytes, Verified);
    if (!EFI_ERROR (Status) && (Bytes != sizeof (Verified) ||
        CompareMem (Verified, Record, sizeof (Verified)) != 0)) Status = EFI_DEVICE_ERROR;
  }
  CloseStatus = File->Close (File);
  return EFI_ERROR (Status) ? Status : CloseStatus;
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
