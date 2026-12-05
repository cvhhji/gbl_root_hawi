/*
 * Copyright (c) 2026, contributors to the canoe ABL tree.
 * SPDX-License-Identifier: BSD-3-Clause
 */
#ifndef __SUPER_FB_MENU_H__
#define __SUPER_FB_MENU_H__

#include <Uefi.h>
#include <Protocol/DevicePath.h>
#include <Protocol/SimpleFileSystem.h>

#define SFB_BOOT_FILE_PATH  L"\\EFI\\BOOT\\BOOTAA64.EFI"
#define SFB_DESC_FILE_PATH  L"\\EFI\\DESC"

#define SFB_BOOTENTRIES_PATH  L"\\BOOTENTRIES"

#define SFB_DRIVER_LIST_NAME  L"DRIVER.LIST"

#define SFB_LIST_MAX_BYTES    8192

#define SFB_DESC_CHARS       48
#define SFB_PATH_CHARS       256
#define SFB_MAX_ENTRIES      24
#define SFB_MAX_DIR_ENTRIES  128

#define SFB_MAX_SUBMENU_DEPTH  8

#define SFB_NO_INDEX  ((UINTN)-1)

typedef enum {

  SfbEntryEfiFile = 0,

  SfbEntrySubmenu,

  SfbEntryFastboot,
  SfbEntrySelector,
  SfbEntryLanguage,

  SfbEntryBack,

  SfbEntryPowerOff,
  SfbEntryRestart
} SFB_ENTRY_KIND;

typedef struct {
  SFB_ENTRY_KIND            Kind;

  BOOLEAN                   IsCustom;

  BOOLEAN                   NoDefault;
  CHAR16                    Desc[SFB_DESC_CHARS];
  CHAR16                    Path[SFB_PATH_CHARS];

  CHAR16                    VolLabel[SFB_DESC_CHARS];
  EFI_HANDLE                Volume;

  EFI_DEVICE_PATH_PROTOCOL  *DevicePath;
} SFB_BOOT_ENTRY;

typedef struct {
  SFB_BOOT_ENTRY  Entry[SFB_MAX_ENTRIES];
  UINTN           Count;
  UINTN           EntryLimit;

  UINTN           DefaultIndex;

  BOOLEAN         DefaultIsPersisted;
} SFB_MENU_STATE;

typedef enum {
  SfbKeyTimeout = 0,
  SfbKeyUp,
  SfbKeyDown,
  SfbKeySelect
} SFB_KEY;

EFI_STATUS
SfbStartFatStack (VOID);

EFI_STATUS
SfbLocateVolumes (OUT EFI_HANDLE **Handles, OUT UINTN *Count);

BOOLEAN
SfbIsFatVolume (IN EFI_HANDLE Volume);

BOOLEAN
SfbIsSettingsVolume (IN EFI_HANDLE Volume);

BOOLEAN
SfbIsExt4Volume (IN EFI_HANDLE Volume);

CONST CHAR16 *
SfbVolumeRootPrefix (IN EFI_HANDLE Volume);

EFI_STATUS
SfbOpenVolumeRoot (IN EFI_HANDLE Volume, OUT EFI_FILE_PROTOCOL **Root);

BOOLEAN
SfbFileExists (IN EFI_FILE_PROTOCOL *Root, IN CONST CHAR16 *Path);

EFI_STATUS
SfbReadFileBytes (IN EFI_FILE_PROTOCOL *Root,
                  IN CONST CHAR16      *Path,
                  OUT VOID             *Buffer,
                  IN UINTN             MaxBytes,
                  OUT UINTN            *BytesRead);

BOOLEAN
SfbIsEfiDriverFile (IN EFI_FILE_PROTOCOL *Root, IN CONST CHAR16 *Path);

VOID
SfbConnectAll (VOID);

VOID
SfbReadAnsiDescription (IN EFI_FILE_PROTOCOL *Root,
                        IN CONST CHAR16      *Path,
                        OUT CHAR16           *Out,
                        IN UINTN             OutChars);

VOID
SfbGetVolumeLabel (IN EFI_FILE_PROTOCOL *Root,
                   OUT CHAR16           *Out,
                   IN UINTN             OutChars);

#define SFB_STORE_SLOT_BYTES  1024
#define SFB_STORE_SLOTS       3

#define SFB_STORE_DEFAULT  1
#define SFB_STORE_CUSTOM   2
#define SFB_STORE_LANGUAGE 0

EFI_STATUS
SfbStoreWrite (IN UINTN Slot, IN CONST CHAR8 *Text);

EFI_STATUS
SfbStoreRead (IN UINTN Slot, OUT CHAR8 *Out, IN UINTN OutBytes);

VOID
SfbBuildMenu (OUT SFB_MENU_STATE *Menu);

EFI_STATUS
SfbBuildSubMenu (OUT SFB_MENU_STATE *Menu,
                 IN EFI_HANDLE      Volume,
                 IN CONST CHAR16    *EntriesPath);

VOID
SfbFreeMenu (IN OUT SFB_MENU_STATE *Menu);

EFI_STATUS
SfbSaveDefaultEntry (IN CONST SFB_BOOT_ENTRY *Entry);

EFI_STATUS
SfbSaveCustomEntry (IN CONST SFB_BOOT_ENTRY *Entry);

EFI_STATUS
SfbLaunchEntry (IN CONST SFB_BOOT_ENTRY *Entry,
                IN BOOLEAN              Temporary,
                IN BOOLEAN              ClearScreen);

EFI_STATUS
SfbLoadDriver (IN EFI_HANDLE Volume, IN CONST CHAR16 *Path);

BOOLEAN
SfbLaunchDefaultEntry (VOID);

EFI_STATUS
SfbMakeFileEntry (IN EFI_HANDLE        Volume,
                  IN CONST CHAR16      *PathOnVolume,
                  IN CONST CHAR16      *Desc,
                  OUT SFB_BOOT_ENTRY   *Entry);

VOID
SfbFreeEntry (IN OUT SFB_BOOT_ENTRY *Entry);

BOOLEAN
SfbRunBootMenu (VOID);

VOID
SfbRunFileBrowser (VOID);

VOID
SfbShowFastbootMode (VOID);

VOID
SfbShowEnteringMenu (VOID);

VOID
SfbShowBootingScreen (IN CONST CHAR16 *Name,
                      IN CONST CHAR16 *FilePath,
                      IN BOOLEAN       ClearScreen);

SFB_KEY
SfbWaitForKey (IN UINT32 TimeoutMs);

#define SFB_VISIBLE_ROWS  12

VOID
SfbBeginScreen (IN CONST CHAR16 *Title, IN CONST CHAR16 *Subtitle OPTIONAL,
                IN UINTN ContentRows);

VOID
SfbEndScreen (IN CONST CHAR16 *Footer);

VOID EFIAPI
SfbDrawRow (IN BOOLEAN      Selected,
            IN CONST CHAR16 *Marker,
            IN CONST CHAR16 *Text);

UINTN
SfbWindowStart (IN UINTN Cursor, IN UINTN Count, IN UINTN Rows);

VOID
SfbMoveCursor (IN OUT UINTN *Cursor, IN UINTN Count, IN SFB_KEY Key);

VOID
SfbReportStatus (IN CONST CHAR16 *What, IN EFI_STATUS Status);

VOID
SfbShowEnteringScreen (IN CONST CHAR16 *What);

VOID
SfbDebounceMenuExit (VOID);

VOID
SfbInitializeText (VOID);

BOOLEAN
SfbChineseAvailable (VOID);

BOOLEAN
SfbIsChinese (VOID);

UINTN
SfbTextColumns (VOID);

UINTN EFIAPI
SfbTextLines (IN CONST CHAR16 *Text);

EFI_STATUS
SfbSetChinese (IN BOOLEAN Chinese);

CONST CHAR16 * EFIAPI
SfbText (IN CONST CHAR16 *Text);

VOID EFIAPI
SfbClearScreen (IN UINTN Rows);

UINTN EFIAPI
SfbPrint (IN CONST CHAR16 *Format, ...);

UINTN EFIAPI
SfbFormat (OUT CHAR16 *Buffer, IN UINTN BufferSize, IN CONST CHAR16 *Format, ...);

#endif
