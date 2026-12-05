/*
 * Boot entry list, persistence and launching for the super-fastboot boot menu.
 *
 * Two records in the ESP tail store back the menu (see SuperFbStore.c):
 *   slot SFB_STORE_DEFAULT - the entry the 5 second timeout launches
 *   slot SFB_STORE_CUSTOM  - the single user-added entry, from the file browser
 *
 * Copyright (c) 2026, contributors to the canoe ABL tree.
 * SPDX-License-Identifier: BSD-3-Clause
 */

#include "SuperFbMenu.h"

#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/DebugLib.h>
#include <Library/DevicePathLib.h>
#include <Library/MemoryAllocationLib.h>
#include <Library/PrintLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>
#include <Protocol/Security.h>
#include <Protocol/Security2.h>

CONST CHAR8 *gSfbEntriesModuleTag = "SuperFbEntries";

#define SFB_RECORD_TAG    "SFB1"
#define SFB_RECORD_FIELD  '|'

VOID
SfbFreeEntry (IN OUT SFB_BOOT_ENTRY *Entry)
{
  if (Entry->DevicePath != NULL) {
    FreePool (Entry->DevicePath);
    Entry->DevicePath = NULL;
  }
}

EFI_STATUS
SfbMakeFileEntry (IN EFI_HANDLE      Volume,
                  IN CONST CHAR16    *PathOnVolume,
                  IN CONST CHAR16    *Desc,
                  OUT SFB_BOOT_ENTRY *Entry)
{
  EFI_FILE_PROTOCOL  *Root = NULL;

  ZeroMem (Entry, sizeof (*Entry));

  Entry->Kind = SfbEntryEfiFile;
  Entry->Volume = Volume;
  StrnCpyS (Entry->Path, SFB_PATH_CHARS, PathOnVolume, SFB_PATH_CHARS - 1);
  StrnCpyS (Entry->Desc, SFB_DESC_CHARS, Desc, SFB_DESC_CHARS - 1);

  if (!EFI_ERROR (SfbOpenVolumeRoot (Volume, &Root)) && Root != NULL) {
    SfbGetVolumeLabel (Root, Entry->VolLabel, SFB_DESC_CHARS);
    Root->Close (Root);
  }

  Entry->DevicePath = FileDevicePath (Volume, PathOnVolume);
  if (Entry->DevicePath == NULL) {
    return EFI_OUT_OF_RESOURCES;
  }

  return EFI_SUCCESS;
}

STATIC
VOID
SfbAppendAscii (IN OUT CHAR8    *Buffer,
                IN UINTN        BufferBytes,
                IN CONST CHAR16 *Text)
{
  UINTN  Out = AsciiStrLen (Buffer);
  UINTN  Index;

  for (Index = 0; Text[Index] != L'\0' && Out + 1 < BufferBytes; Index++) {
    CHAR16  Ch = Text[Index];

    if (Ch < 0x20 || Ch > 0x7e || Ch == SFB_RECORD_FIELD) {
      continue;
    }
    Buffer[Out++] = (CHAR8)Ch;
  }

  Buffer[Out] = '\0';
}

STATIC
VOID
SfbAppendSeparator (IN OUT CHAR8 *Buffer, IN UINTN BufferBytes)
{
  UINTN  Out = AsciiStrLen (Buffer);

  if (Out + 1 < BufferBytes) {
    Buffer[Out] = SFB_RECORD_FIELD;
    Buffer[Out + 1] = '\0';
  }
}

STATIC
CONST CHAR8 *
SfbTakeField (IN CONST CHAR8 *Record, OUT CHAR16 *Out, IN UINTN OutChars)
{
  UINTN  Index = 0;

  while (Record[Index] != '\0' && Record[Index] != SFB_RECORD_FIELD) {
    if (Index + 1 < OutChars) {
      Out[Index] = (CHAR16)Record[Index];
    }
    Index++;
  }

  Out[(Index < OutChars - 1) ? Index : OutChars - 1] = L'\0';

  return (Record[Index] == SFB_RECORD_FIELD) ? &Record[Index + 1]
                                             : &Record[Index];
}

STATIC
EFI_STATUS
SfbSaveEntryRecord (IN UINTN Slot, IN CONST SFB_BOOT_ENTRY *Entry)
{
  CHAR8  Record[SFB_STORE_SLOT_BYTES];

  if (Entry->Kind != SfbEntryEfiFile || Entry->Path[0] == L'\0') {
    return EFI_UNSUPPORTED;
  }

  AsciiStrCpyS (Record, sizeof (Record), SFB_RECORD_TAG);
  SfbAppendSeparator (Record, sizeof (Record));
  SfbAppendAscii (Record, sizeof (Record), Entry->VolLabel);
  SfbAppendSeparator (Record, sizeof (Record));
  SfbAppendAscii (Record, sizeof (Record), Entry->Path);
  SfbAppendSeparator (Record, sizeof (Record));
  SfbAppendAscii (Record, sizeof (Record), Entry->Desc);

  DEBUG ((EFI_D_INFO, "SFB: store slot %u <- '%a'\n", (UINT32)Slot, Record));

  return SfbStoreWrite (Slot, Record);
}

STATIC
EFI_STATUS
SfbResolveRecord (IN CONST CHAR16    *WantLabel,
                  IN CONST CHAR16    *Path,
                  IN CONST CHAR16    *Desc,
                  OUT SFB_BOOT_ENTRY *Entry)
{
  EFI_STATUS  Status;
  EFI_HANDLE  *Volumes = NULL;
  UINTN       VolumeCount = 0;
  UINTN       Index;
  EFI_HANDLE  Fallback = NULL;
  EFI_HANDLE  Chosen = NULL;

  ZeroMem (Entry, sizeof (*Entry));

  Status = SfbLocateVolumes (&Volumes, &VolumeCount);
  if (EFI_ERROR (Status) || Volumes == NULL) {
    return EFI_NOT_FOUND;
  }

  for (Index = 0; Index < VolumeCount && Chosen == NULL; Index++) {
    EFI_FILE_PROTOCOL  *Root = NULL;
    CHAR16             Label[SFB_DESC_CHARS];

    if (EFI_ERROR (SfbOpenVolumeRoot (Volumes[Index], &Root)) || Root == NULL) {
      continue;
    }

    if (SfbFileExists (Root, Path)) {
      SfbGetVolumeLabel (Root, Label, SFB_DESC_CHARS);

      if (WantLabel[0] != L'\0' && StrCmp (Label, WantLabel) == 0) {
        Chosen = Volumes[Index];
      } else if (Fallback == NULL) {
        Fallback = Volumes[Index];
      }
    }

    Root->Close (Root);
  }

  if (Chosen == NULL) {
    Chosen = Fallback;
  }

  FreePool (Volumes);

  if (Chosen == NULL) {
    return EFI_NOT_FOUND;
  }

  Status = SfbMakeFileEntry (Chosen, Path, Desc, Entry);
  if (EFI_ERROR (Status)) {
    return Status;
  }

  if (WantLabel[0] != L'\0') {
    StrnCpyS (Entry->VolLabel, SFB_DESC_CHARS, WantLabel, SFB_DESC_CHARS - 1);
  }

  return EFI_SUCCESS;
}

STATIC
EFI_STATUS
SfbLoadEntryRecord (IN UINTN Slot, OUT SFB_BOOT_ENTRY *Entry)
{
  EFI_STATUS   Status;
  CHAR8        Record[SFB_STORE_SLOT_BYTES];
  CONST CHAR8  *Cursor;
  CHAR16       Tag[8];
  CHAR16       Label[SFB_DESC_CHARS];
  CHAR16       Path[SFB_PATH_CHARS];
  CHAR16       Desc[SFB_DESC_CHARS];

  ZeroMem (Entry, sizeof (*Entry));

  Status = SfbStoreRead (Slot, Record, sizeof (Record));
  if (EFI_ERROR (Status)) {
    return Status;
  }

  if (Record[0] == '\0') {
    return EFI_NOT_FOUND;
  }

  Cursor = SfbTakeField (Record, Tag, ARRAY_SIZE (Tag));
  if (StrCmp (Tag, L"SFB1") != 0) {
    DEBUG ((EFI_D_ERROR, "SFB: store slot %u is not a record\n", (UINT32)Slot));
    return EFI_VOLUME_CORRUPTED;
  }

  Cursor = SfbTakeField (Cursor, Label, SFB_DESC_CHARS);
  Cursor = SfbTakeField (Cursor, Path, SFB_PATH_CHARS);
  SfbTakeField (Cursor, Desc, SFB_DESC_CHARS);

  if (Path[0] != L'\\') {
    DEBUG ((EFI_D_ERROR, "SFB: store slot %u has a bad path\n", (UINT32)Slot));
    return EFI_VOLUME_CORRUPTED;
  }

  return SfbResolveRecord (Label, Path, Desc, Entry);
}

EFI_STATUS
SfbSaveDefaultEntry (IN CONST SFB_BOOT_ENTRY *Entry)
{
  return SfbSaveEntryRecord (SFB_STORE_DEFAULT, Entry);
}

EFI_STATUS
SfbSaveCustomEntry (IN CONST SFB_BOOT_ENTRY *Entry)
{
  return SfbSaveEntryRecord (SFB_STORE_CUSTOM, Entry);
}

STATIC
BOOLEAN
SfbSameDevicePath (IN CONST EFI_DEVICE_PATH_PROTOCOL *A,
                   IN CONST EFI_DEVICE_PATH_PROTOCOL *B)
{
  UINTN  SizeA;
  UINTN  SizeB;

  if (A == NULL || B == NULL) {
    return FALSE;
  }

  SizeA = GetDevicePathSize ((EFI_DEVICE_PATH_PROTOCOL *)A);
  SizeB = GetDevicePathSize ((EFI_DEVICE_PATH_PROTOCOL *)B);

  return (BOOLEAN)(SizeA == SizeB && CompareMem (A, B, SizeA) == 0);
}

STATIC
VOID
SfbAppendBuiltIn (IN OUT SFB_MENU_STATE *Menu,
                  IN SFB_ENTRY_KIND     Kind,
                  IN CONST CHAR16       *Desc)
{
  SFB_BOOT_ENTRY  *Entry;

  if (Menu->Count >= Menu->EntryLimit) {
    return;
  }

  Entry = &Menu->Entry[Menu->Count];
  ZeroMem (Entry, sizeof (*Entry));
  Entry->Kind = Kind;
  StrnCpyS (Entry->Desc, SFB_DESC_CHARS, Desc, SFB_DESC_CHARS - 1);
  Menu->Count++;
}

STATIC
BOOLEAN
SfbNextLine (IN OUT CONST CHAR8 **Cursor, OUT CHAR8 *Line, IN UINTN LineBytes)
{
  CONST CHAR8  *Ptr = *Cursor;
  UINTN        Count = 0;

  if (*Ptr == '\0') {
    return FALSE;
  }

  while (*Ptr != '\0' && *Ptr != '\n') {
    if (*Ptr != '\r' && Count + 1 < LineBytes) {
      Line[Count++] = *Ptr;
    }
    Ptr++;
  }

  if (*Ptr == '\n') {
    Ptr++;
  }

  Line[Count] = '\0';
  *Cursor = Ptr;

  return TRUE;
}

STATIC
BOOLEAN
SfbAsciiRelPathToUnicode (IN CONST CHAR8 *Rel, OUT CHAR16 *Out, IN UINTN OutChars)
{
  UINTN  Count;

  while (*Rel == ' ' || *Rel == '\t') {
    Rel++;
  }
  if (*Rel == '\0' || *Rel == '#') {
    return FALSE;
  }

  while (*Rel == '/' || *Rel == '\\') {
    Rel++;
  }

  if (OutChars < 2) {
    return FALSE;
  }

  Count = 0;
  Out[Count++] = L'\\';

  for (; *Rel != '\0' && Count + 1 < OutChars; Rel++) {
    CHAR8  Ch = *Rel;

    if (Ch == '/') {
      Ch = '\\';
    }
    if ((UINT8)Ch < 0x20 || (UINT8)Ch > 0x7e) {
      continue;
    }
    Out[Count++] = (CHAR16)Ch;
  }

  while (Count > 1 && (Out[Count - 1] == L' ' || Out[Count - 1] == L'\\')) {
    Count--;
  }
  Out[Count] = L'\0';

  return (BOOLEAN)(Count > 1);
}

STATIC
BOOLEAN
SfbParseBootEntryLine (IN CONST CHAR8 *Line,
                       OUT CHAR16     *Name,
                       IN UINTN       NameChars,
                       OUT CHAR16     *Path,
                       IN UINTN       PathChars,
                       OUT BOOLEAN    *NoDefault,
                       OUT BOOLEAN    *IsSubmenu)
{
  CONST CHAR8  *Colon = NULL;
  CONST CHAR8  *Ptr;
  UINTN        Count = 0;

  if (NoDefault != NULL) {
    *NoDefault = FALSE;
  }
  if (IsSubmenu != NULL) {
    *IsSubmenu = FALSE;
  }

  while (*Line == ' ' || *Line == '\t') {
    Line++;
  }
  if (*Line == '\0' || *Line == '#') {
    return FALSE;
  }

  if (*Line == '%') {
    if (IsSubmenu != NULL) {
      *IsSubmenu = TRUE;
    }
    Line++;
  } else if (*Line == '$') {
    if (NoDefault != NULL) {
      *NoDefault = TRUE;
    }
    Line++;
  }

  for (Ptr = Line; *Ptr != '\0'; Ptr++) {
    if (*Ptr == ':') {
      Colon = Ptr;
      break;
    }
  }
  if (Colon == NULL) {
    return FALSE;
  }

  for (Ptr = Line; Ptr < Colon && Count + 1 < NameChars; Ptr++) {
    if ((UINT8)*Ptr < 0x20 || (UINT8)*Ptr > 0x7e) {
      continue;
    }
    Name[Count++] = (CHAR16)*Ptr;
  }
  while (Count > 0 && Name[Count - 1] == L' ') {
    Count--;
  }
  Name[Count] = L'\0';
  if (Count == 0) {
    return FALSE;
  }

  return SfbAsciiRelPathToUnicode (Colon + 1, Path, PathChars);
}

STATIC
VOID
SfbJoinRoot (IN CONST CHAR16 *RootPrefix,
             IN CONST CHAR16 *Suffix,
             OUT CHAR16      *Out,
             IN UINTN        OutChars)
{
  StrnCpyS (Out, OutChars, RootPrefix, OutChars - 1);
  StrnCatS (Out, OutChars, Suffix, OutChars - StrLen (Out) - 1);
}

STATIC
VOID
SfbAppendEntriesFile (IN OUT SFB_MENU_STATE *Menu,
                      IN EFI_HANDLE         Volume,
                      IN EFI_FILE_PROTOCOL  *Root,
                      IN CONST CHAR16       *RootPrefix,
                      IN CONST CHAR16       *EntriesPath)
{
  CHAR8        *Buffer;
  UINTN        Size = 0;
  CONST CHAR8  *Cursor;
  CHAR8        Line[SFB_PATH_CHARS + SFB_DESC_CHARS + 4];

  Buffer = AllocateZeroPool (SFB_LIST_MAX_BYTES + 1);
  if (Buffer == NULL) {
    return;
  }

  if (EFI_ERROR (SfbReadFileBytes (Root, EntriesPath, Buffer,
                                   SFB_LIST_MAX_BYTES, &Size))) {
    FreePool (Buffer);
    return;
  }
  Buffer[Size] = '\0';

  Cursor = Buffer;
  while (SfbNextLine (&Cursor, Line, sizeof (Line))) {
    CHAR16          Name[SFB_DESC_CHARS];
    CHAR16          RelPath[SFB_PATH_CHARS];
    CHAR16          Path[SFB_PATH_CHARS];
    SFB_BOOT_ENTRY  *Slot;
    UINTN           Index;
    BOOLEAN         Duplicate = FALSE;
    BOOLEAN         NoDefault = FALSE;
    BOOLEAN         IsSubmenu = FALSE;

    if (Menu->Count >= Menu->EntryLimit) {
      DEBUG ((EFI_D_ERROR, "SFB: entry list full, ENTRIES truncated\n"));
      break;
    }

    if (!SfbParseBootEntryLine (Line, Name, SFB_DESC_CHARS, RelPath,
                                SFB_PATH_CHARS, &NoDefault, &IsSubmenu)) {
      continue;
    }

    SfbJoinRoot (RootPrefix, RelPath, Path, SFB_PATH_CHARS);

    if (!SfbFileExists (Root, Path)) {
      DEBUG ((EFI_D_INFO, "SFB: ENTRIES '%s' -> '%s' not present\n",
              Name, Path));
      continue;
    }

    Slot = &Menu->Entry[Menu->Count];

    if (IsSubmenu) {

      ZeroMem (Slot, sizeof (*Slot));
      Slot->Kind = SfbEntrySubmenu;
      Slot->Volume = Volume;
      StrnCpyS (Slot->Path, SFB_PATH_CHARS, Path, SFB_PATH_CHARS - 1);
      StrnCpyS (Slot->Desc, SFB_DESC_CHARS, Name, SFB_DESC_CHARS - 1);
      DEBUG ((EFI_D_INFO, "SFB: submenu entry '%s' -> '%s'\n", Name, Path));
      Menu->Count++;
      continue;
    }

    if (EFI_ERROR (SfbMakeFileEntry (Volume, Path, Name, Slot))) {
      continue;
    }
    Slot->NoDefault = NoDefault;

    for (Index = 0; Index < Menu->Count; Index++) {
      if (SfbSameDevicePath (Menu->Entry[Index].DevicePath, Slot->DevicePath)) {
        Duplicate = TRUE;
        break;
      }
    }
    if (Duplicate) {
      SfbFreeEntry (Slot);
      continue;
    }

    DEBUG ((EFI_D_INFO, "SFB: ENTRIES entry '%s' -> '%s'\n", Name, Path));
    Menu->Count++;
  }

  FreePool (Buffer);
}

STATIC
VOID
SfbScanVolumes (IN OUT SFB_MENU_STATE *Menu)
{
  EFI_STATUS         Status;
  EFI_HANDLE         *Volumes = NULL;
  UINTN              VolumeCount = 0;
  UINTN              Index;
  UINT32             NoName = 0;

  Status = SfbLocateVolumes (&Volumes, &VolumeCount);
  if (EFI_ERROR (Status) || Volumes == NULL) {
    DEBUG ((EFI_D_INFO, "SFB: no boot volumes: %r\n", Status));
    return;
  }

  for (Index = 0; Index < VolumeCount; Index++) {
    EFI_FILE_PROTOCOL  *Root = NULL;
    CONST CHAR16       *RootPrefix;
    CHAR16             BootPath[SFB_PATH_CHARS];
    CHAR16             DescPath[SFB_PATH_CHARS];
    CHAR16             BootentriesPath[SFB_PATH_CHARS];
    CHAR16             Desc[SFB_DESC_CHARS];

    if (Menu->Count >= Menu->EntryLimit) {
      DEBUG ((EFI_D_ERROR, "SFB: entry list full, %u volumes not scanned\n",
              (UINT32)(VolumeCount - Index)));
      break;
    }

    RootPrefix = SfbVolumeRootPrefix (Volumes[Index]);
    SfbJoinRoot (RootPrefix, SFB_BOOT_FILE_PATH, BootPath, SFB_PATH_CHARS);
    SfbJoinRoot (RootPrefix, SFB_DESC_FILE_PATH, DescPath, SFB_PATH_CHARS);
    SfbJoinRoot (RootPrefix, SFB_BOOTENTRIES_PATH, BootentriesPath,
                 SFB_PATH_CHARS);

    Status = SfbOpenVolumeRoot (Volumes[Index], &Root);
    if (EFI_ERROR (Status) || Root == NULL) {
      continue;
    }

    SfbAppendEntriesFile (Menu, Volumes[Index], Root, RootPrefix,
                          BootentriesPath);

    if (Menu->Count < Menu->EntryLimit &&
        SfbFileExists (Root, BootPath)) {
      SFB_BOOT_ENTRY  *Slot = &Menu->Entry[Menu->Count];

      Desc[0] = L'\0';
      SfbReadAnsiDescription (Root, DescPath, Desc, SFB_DESC_CHARS);
      if (Desc[0] == L'\0') {
        UnicodeSPrint (Desc, sizeof (Desc), L"NONAME%u", NoName++);
      }

      Status = SfbMakeFileEntry (Volumes[Index], BootPath, Desc, Slot);
      if (!EFI_ERROR (Status)) {
        UINTN    Prev;
        BOOLEAN  Duplicate = FALSE;

        for (Prev = 0; Prev < Menu->Count; Prev++) {
          if (SfbSameDevicePath (Menu->Entry[Prev].DevicePath,
                                 Slot->DevicePath)) {
            Duplicate = TRUE;
            break;
          }
        }

        if (Duplicate) {
          SfbFreeEntry (Slot);
        } else {
          DEBUG ((EFI_D_INFO, "SFB: boot entry '%s' on volume %u\n",
                  Desc, (UINT32)Index));
          Menu->Count++;
        }
      }
    }

    Root->Close (Root);
  }

  FreePool (Volumes);
}

STATIC
VOID
SfbAppendCustomEntry (IN OUT SFB_MENU_STATE *Menu)
{
  SFB_BOOT_ENTRY  Custom;
  UINTN           Index;

  if (EFI_ERROR (SfbLoadEntryRecord (SFB_STORE_CUSTOM, &Custom))) {
    return;
  }

  for (Index = 0; Index < Menu->Count; Index++) {
    if (SfbSameDevicePath (Menu->Entry[Index].DevicePath, Custom.DevicePath)) {
      SfbFreeEntry (&Custom);
      return;
    }
  }

  if (Menu->Count >= Menu->EntryLimit) {
    SfbFreeEntry (&Custom);
    return;
  }

  Custom.IsCustom = TRUE;
  if (Custom.Desc[0] == L'\0') {
    StrnCpyS (Custom.Desc, SFB_DESC_CHARS, L"Custom entry", SFB_DESC_CHARS - 1);
  }

  CopyMem (&Menu->Entry[Menu->Count], &Custom, sizeof (Custom));
  Menu->Count++;
}

STATIC
VOID
SfbResolveDefault (IN OUT SFB_MENU_STATE *Menu)
{
  SFB_BOOT_ENTRY  Saved;
  UINTN           Index;

  Menu->DefaultIndex = SFB_NO_INDEX;
  Menu->DefaultIsPersisted = FALSE;

  if (!EFI_ERROR (SfbLoadEntryRecord (SFB_STORE_DEFAULT, &Saved))) {
    for (Index = 0; Index < Menu->Count; Index++) {
      if (SfbSameDevicePath (Menu->Entry[Index].DevicePath, Saved.DevicePath)) {
        Menu->DefaultIndex = Index;
        Menu->DefaultIsPersisted = TRUE;
        break;
      }
    }
    SfbFreeEntry (&Saved);
  }
  if (Menu->DefaultIndex == SFB_NO_INDEX) {
    for (Index = 0; Index < Menu->Count; Index++) {
      if (Menu->Entry[Index].Kind == SfbEntryEfiFile &&
          SfbIsExt4Volume (Menu->Entry[Index].Volume) &&
          StrCmp (Menu->Entry[Index].Path, L"\\efisp\\boot.efi") == 0 &&
          !Menu->Entry[Index].NoDefault) {
        Menu->DefaultIndex = Index;
        return;
      }
    }
    for (Index = 0; Index < Menu->Count; Index++) {
      if (Menu->Entry[Index].Kind == SfbEntryEfiFile) {
        Menu->DefaultIndex = Index;
        break;
      }
    }
  }
}

VOID
SfbBuildMenu (OUT SFB_MENU_STATE *Menu)
{
  ZeroMem (Menu, sizeof (*Menu));
  Menu->DefaultIndex = SFB_NO_INDEX;
  Menu->EntryLimit = SFB_MAX_ENTRIES - 5;

  SfbScanVolumes (Menu);
  SfbAppendCustomEntry (Menu);

  Menu->EntryLimit = SFB_MAX_ENTRIES;
  SfbAppendBuiltIn (Menu, SfbEntryFastboot, L"Enter Fastboot");
  SfbAppendBuiltIn (Menu, SfbEntrySelector, L"Enter EFI Program Selector");
  SfbAppendBuiltIn (Menu, SfbEntryLanguage, L"Language");
  SfbAppendBuiltIn (Menu, SfbEntryPowerOff, L"Power Off");
  SfbAppendBuiltIn (Menu, SfbEntryRestart, L"Restart");

  SfbResolveDefault (Menu);
}

VOID
SfbFreeMenu (IN OUT SFB_MENU_STATE *Menu)
{
  UINTN  Index;

  for (Index = 0; Index < Menu->Count; Index++) {
    SfbFreeEntry (&Menu->Entry[Index]);
  }

  Menu->Count = 0;
  Menu->DefaultIndex = SFB_NO_INDEX;
}

EFI_STATUS
SfbBuildSubMenu (OUT SFB_MENU_STATE *Menu,
                 IN EFI_HANDLE      Volume,
                 IN CONST CHAR16    *EntriesPath)
{
  EFI_FILE_PROTOCOL  *Root = NULL;
  CONST CHAR16       *RootPrefix;

  ZeroMem (Menu, sizeof (*Menu));
  Menu->DefaultIndex = SFB_NO_INDEX;
  Menu->EntryLimit = SFB_MAX_ENTRIES - 1;

  if (Volume == NULL || EntriesPath == NULL || EntriesPath[0] == L'\0') {
    return EFI_INVALID_PARAMETER;
  }

  RootPrefix = SfbVolumeRootPrefix (Volume);
  if (!EFI_ERROR (SfbOpenVolumeRoot (Volume, &Root)) && Root != NULL) {
    SfbAppendEntriesFile (Menu, Volume, Root, RootPrefix, EntriesPath);
    Root->Close (Root);
  }

  Menu->EntryLimit = SFB_MAX_ENTRIES;
  SfbAppendBuiltIn (Menu, SfbEntryBack, L"Back");
  return EFI_SUCCESS;
}

STATIC EFI_SECURITY_ARCH_PROTOCOL          *mSfbSec      = NULL;
STATIC EFI_SECURITY2_ARCH_PROTOCOL         *mSfbSec2     = NULL;

STATIC
EFI_STATUS
EFIAPI
SfbAllowState (IN CONST EFI_SECURITY_ARCH_PROTOCOL *This,
               IN UINT32                           AuthenticationStatus,
               IN CONST EFI_DEVICE_PATH_PROTOCOL   *File)
{
  return EFI_SUCCESS;
}

STATIC
EFI_STATUS
EFIAPI
SfbAllowAuth (IN CONST EFI_SECURITY2_ARCH_PROTOCOL *This,
              IN CONST EFI_DEVICE_PATH_PROTOCOL    *DevicePath,
              IN VOID                              *FileBuffer,
              IN UINTN                             FileSize,
              IN BOOLEAN                           BootPolicy)
{
  return EFI_SUCCESS;
}

STATIC
VOID
SfbBypassSecurity (VOID)
{
  mSfbSec = NULL;
  mSfbSec2 = NULL;
  if (!EFI_ERROR (gBS->LocateProtocol (&gEfiSecurityArchProtocolGuid, NULL,
                                       (VOID **)&mSfbSec)) && mSfbSec != NULL) {
    mSfbSec->FileAuthenticationState = SfbAllowState;
  }

  if (!EFI_ERROR (gBS->LocateProtocol (&gEfiSecurity2ArchProtocolGuid, NULL,
                                       (VOID **)&mSfbSec2)) && mSfbSec2 != NULL) {
    mSfbSec2->FileAuthentication = SfbAllowAuth;
  }
}

EFI_STATUS
SfbLoadDriver (IN EFI_HANDLE Volume, IN CONST CHAR16 *Path)
{
  EFI_STATUS                Status;
  EFI_DEVICE_PATH_PROTOCOL  *DevicePath;
  EFI_HANDLE                ImageHandle = NULL;

  if (Volume == NULL || Path == NULL || Path[0] == L'\0') {
    return EFI_INVALID_PARAMETER;
  }

  DevicePath = FileDevicePath (Volume, Path);
  if (DevicePath == NULL) {
    return EFI_OUT_OF_RESOURCES;
  }

  SfbBypassSecurity ();
  Status = gBS->LoadImage (FALSE, gImageHandle, DevicePath, NULL, 0,
                           &ImageHandle);
  FreePool (DevicePath);

  if (EFI_ERROR (Status)) {
    DEBUG ((EFI_D_ERROR, "SFB: driver LoadImage '%s' failed: %r\n",
            Path, Status));
    return Status;
  }

  Status = gBS->StartImage (ImageHandle, NULL, NULL);
  DEBUG ((EFI_D_INFO, "SFB: driver '%s' start: %r\n", Path, Status));

  return Status;
}

STATIC
VOID
SfbDirOf (IN CONST CHAR16 *Path, OUT CHAR16 *Out, IN UINTN OutChars)
{
  UINTN  Index;
  UINTN  LastSep = 0;

  StrnCpyS (Out, OutChars, Path, OutChars - 1);

  for (Index = 0; Out[Index] != L'\0'; Index++) {
    if (Out[Index] == L'\\') {
      LastSep = Index;
    }
  }

  if (LastSep == 0) {
    Out[0] = L'\\';
    Out[1] = L'\0';
  } else {
    Out[LastSep] = L'\0';
  }
}

STATIC
VOID
SfbJoinChild (IN OUT CHAR16 *Path, IN UINTN OutChars, IN CONST CHAR16 *Child)
{
  if (!(Path[0] == L'\\' && Path[1] == L'\0')) {
    StrnCatS (Path, OutChars, L"\\", OutChars - StrLen (Path) - 1);
  }
  StrnCatS (Path, OutChars, Child, OutChars - StrLen (Path) - 1);
}

STATIC
VOID
SfbPreloadDrivers (IN EFI_HANDLE Volume, IN CONST CHAR16 *EntryPath)
{
  EFI_FILE_PROTOCOL  *Root = NULL;
  CHAR16             ListPath[SFB_PATH_CHARS];
  CHAR8              *Buffer;
  UINTN              Size = 0;
  CONST CHAR8        *Cursor;
  CHAR8              Line[SFB_PATH_CHARS];
  BOOLEAN            LoadedAny = FALSE;

  if (Volume == NULL || EntryPath == NULL) {
    return;
  }

  SfbDirOf (EntryPath, ListPath, SFB_PATH_CHARS);
  SfbJoinChild (ListPath, SFB_PATH_CHARS, SFB_DRIVER_LIST_NAME);

  if (EFI_ERROR (SfbOpenVolumeRoot (Volume, &Root)) || Root == NULL) {
    return;
  }

  Buffer = AllocateZeroPool (SFB_LIST_MAX_BYTES + 1);
  if (Buffer == NULL) {
    Root->Close (Root);
    return;
  }

  if (EFI_ERROR (SfbReadFileBytes (Root, ListPath, Buffer, SFB_LIST_MAX_BYTES,
                                   &Size))) {

    FreePool (Buffer);
    Root->Close (Root);
    return;
  }
  Buffer[Size] = '\0';
  Root->Close (Root);

  DEBUG ((EFI_D_INFO, "SFB: DRIVER.LIST '%s' for entry '%s'\n",
          ListPath, EntryPath));

  Cursor = Buffer;
  while (SfbNextLine (&Cursor, Line, sizeof (Line))) {
    CHAR16  RelPath[SFB_PATH_CHARS];
    CHAR16  DriverPath[SFB_PATH_CHARS];

    if (!SfbAsciiRelPathToUnicode (Line, RelPath, SFB_PATH_CHARS)) {
      continue;
    }

    SfbJoinRoot (SfbVolumeRootPrefix (Volume), RelPath, DriverPath,
                 SFB_PATH_CHARS);
    if (!EFI_ERROR (SfbLoadDriver (Volume, DriverPath))) {
      LoadedAny = TRUE;
    }
  }

  FreePool (Buffer);

  if (LoadedAny) {
    SfbConnectAll ();
  }
}

EFI_STATUS
SfbLaunchEntry (IN CONST SFB_BOOT_ENTRY *Entry,
                IN BOOLEAN              Temporary,
                IN BOOLEAN              ClearScreen)
{
  EFI_STATUS  Status;
  EFI_HANDLE  ImageHandle = NULL;
  CHAR16      *ExitData = NULL;
  UINTN       ExitDataSize = 0;

  if (Entry->Kind != SfbEntryEfiFile || Entry->DevicePath == NULL) {
    return EFI_INVALID_PARAMETER;
  }

  SfbShowBootingScreen (Entry->Desc, Entry->Path, ClearScreen);

  if (!Temporary && !Entry->NoDefault) {
    SfbSaveDefaultEntry (Entry);
  }

  SfbPreloadDrivers (Entry->Volume, Entry->Path);

  SfbBypassSecurity();
  Status = gBS->LoadImage (FALSE, gImageHandle, Entry->DevicePath,
                           NULL, 0, &ImageHandle);

  if (EFI_ERROR (Status)) {
    DEBUG ((EFI_D_ERROR, "SFB: LoadImage '%s' failed: %r\n",
            Entry->Path, Status));
    return Status;
  }

  Status = gBS->StartImage (ImageHandle, &ExitDataSize, &ExitData);
  DEBUG ((EFI_D_INFO, "SFB: '%s' returned: %r\n", Entry->Path, Status));

  if (ExitData != NULL) {
    FreePool (ExitData);
  }

  return Status;
}

BOOLEAN
SfbLaunchDefaultEntry (VOID)
{
  SFB_MENU_STATE  Menu;
  BOOLEAN         HasDefault;

  SfbBuildMenu (&Menu);

  HasDefault = (BOOLEAN)(Menu.DefaultIndex != SFB_NO_INDEX &&
                         (Menu.DefaultIsPersisted ||
                          (SfbIsExt4Volume (Menu.Entry[Menu.DefaultIndex].Volume) &&
                           StrCmp (Menu.Entry[Menu.DefaultIndex].Path, L"\\efisp\\boot.efi") == 0 &&
                           !Menu.Entry[Menu.DefaultIndex].NoDefault)));

  if (HasDefault) {
    DEBUG ((EFI_D_INFO, "SFB: launching default entry '%s'\n",
            Menu.Entry[Menu.DefaultIndex].Desc));

    SfbLaunchEntry (&Menu.Entry[Menu.DefaultIndex], FALSE, FALSE);
  }

  SfbFreeMenu (&Menu);

  return HasDefault;
}
