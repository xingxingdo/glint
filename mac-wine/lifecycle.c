typedef void *P;
#define API __declspec(dllimport)
API P FindWindowW(P,P);
API int PostMessageW(P,unsigned,unsigned long long,long long);
API int IsWindowVisible(P);
API int IsIconic(P);
API int ShowWindowAsync(P,int);
API int SetForegroundWindow(P);
API void exit(int);
API unsigned GetEnvironmentVariableA(const char*,char*,unsigned);
void start(void){
 P win=FindWindowW(0,L"Glint");
 if(!win)exit(3);
 char a[16]={0};GetEnvironmentVariableA("GLINT_WINDOW",a,16);
 if(a[0]=='c')exit(PostMessageW(win,0x10,0,0)?0:1);
 if(a[0]=='r'){if(IsIconic(win)||!IsWindowVisible(win))ShowWindowAsync(win,9);SetForegroundWindow(win);}
 exit(IsWindowVisible(win)?0:2);
}
