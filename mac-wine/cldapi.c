// Wine does not implement Cloud Files sync roots. Return HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED).
__declspec(dllexport) int CfUnregisterSyncRoot(const unsigned short *path) {
    (void)path;
    return (int)0x80070032u;
}
