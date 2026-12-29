# Same NTFS 128-bit ID representation as fsutil; no identity observations are cached.
function Get-PortableNativeFileId {
    param([Parameter(Mandatory)][string]$Path,[switch]$Directory)
    $template=@'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace CodexDevToolkit {
    public static class PortableFileIdV1 {
        public const string ImplementationSha256 = "__SOURCE_SHA256__";
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        private static extern SafeFileHandle CreateFileW(string path, uint access, uint share,
            IntPtr security, uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", SetLastError=true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetFileInformationByHandleEx(SafeFileHandle handle, int infoClass,
            [Out] byte[] buffer, uint size);
        public static string Read(string path, bool directory) {
            // Read attributes only; OPEN_EXISTING; open reparse object, never its target.
            // BACKUP_SEMANTICS is required for directories. No privileges are enabled/adjusted.
            using (SafeFileHandle handle = CreateFileW(path, 0x80, 7, IntPtr.Zero, 3, 0x02200000, IntPtr.Zero)) {
                if (handle.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
                byte[] tag = new byte[8];
                if (!GetFileInformationByHandleEx(handle, 9, tag, 8))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                uint attributes = BitConverter.ToUInt32(tag, 0);
                if ((attributes & 0x400) != 0 || ((attributes & 0x10) != 0) != directory)
                    throw new InvalidOperationException("LinkedOrWrongType");
                byte[] info = new byte[24]; // FILE_ID_INFO: 8-byte volume serial + FILE_ID_128.
                if (!GetFileInformationByHandleEx(handle, 18, info, 24))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                byte[] id = new byte[16];
                Buffer.BlockCopy(info, 8, id, 0, 16);
                bool nonzero = false;
                foreach (byte value in id) nonzero |= value != 0;
                if (!nonzero) throw new InvalidOperationException("MissingFileId");
                Array.Reverse(id); // Preserve fsutil's fixed-width numeric hex representation.
                return Convert.ToHexString(id).ToLowerInvariant();
            }
        }
    }
}
'@
    $sourceHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($template))).ToLowerInvariant()
    $nativeType='CodexDevToolkit.PortableFileIdV1' -as [type]
    if(!$nativeType){
        Add-Type -TypeDefinition $template.Replace('__SOURCE_SHA256__',$sourceHash) -ErrorAction Stop
        $nativeType='CodexDevToolkit.PortableFileIdV1' -as [type]
    }
    $identity=$nativeType.GetField('ImplementationSha256',[Reflection.BindingFlags]'Public,Static')
    if(!$identity -or !$identity.IsLiteral -or $identity.FieldType -ne [string] -or $identity.GetRawConstantValue() -cne $sourceHash){throw 'NativeIdentityTypeConflict'}
    try { [CodexDevToolkit.PortableFileIdV1]::Read($Path,[bool]$Directory) }
    catch { throw 'DirectoryIdUnavailable' }
}
