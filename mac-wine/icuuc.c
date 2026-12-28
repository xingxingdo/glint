__declspec(dllexport) int u_strlen(const unsigned short *str) {
    int len = 0;
    while (str[len]) ++len;
    return len;
}
