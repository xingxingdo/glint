typedef unsigned int U;
typedef void *P;
#define API __declspec(dllimport)
API int OpenClipboard(P);
API int CloseClipboard(void);
API P GetClipboardData(U);
API U GetClipboardSequenceNumber(void);
API U DragQueryFileW(P,U,unsigned short *,U);
API int printf(const char*,...);
API void exit(int);
API int WideCharToMultiByte(U,U,P,int,P,int,P,P);
static unsigned short buf[32768];
static char text[131072];
API P GetForegroundWindow(void);
API int GetWindowTextW(P,unsigned short *,int);
API void keybd_event(unsigned char,unsigned char,U,unsigned long long);
API void Sleep(U);
API short GetAsyncKeyState(int);
static int glint(P h){
 return h && GetForegroundWindow()==h && GetWindowTextW(h,buf,30)==5 && buf[0]=='G' && buf[1]=='l' && buf[2]=='i' && buf[3]=='n' && buf[4]=='t';
}
API U GetEnvironmentVariableA(const char*,char*,U);
void start(void){
 P h=GetForegroundWindow();
 if(!glint(h))exit(4);
 for(int i=0;i<40;i++){
 if(!((GetAsyncKeyState(17)|GetAsyncKeyState(16)|GetAsyncKeyState(18)|GetAsyncKeyState(91)|GetAsyncKeyState(92))&0x8000))break;
 Sleep(25);if(i==39)exit(5);
 }
 if(!glint(h))exit(4);
 char spec[8]={0};
 if(GetEnvironmentVariableA("GLINT_SHORTCUT",spec,8)==4){
   unsigned char k=spec[3],mods[]={17,16,18};
   for(int i=0;i<3;i++)if(spec[i]=='1')keybd_event(mods[i],0,0,0);
   keybd_event(k,0,0,0);keybd_event(k,0,2,0);
   for(int i=2;i>=0;i--)if(spec[i]=='1')keybd_event(mods[i],0,2,0);
   exit(0);
 }
 U before=GetClipboardSequenceNumber();
 keybd_event(17,0,0,0);keybd_event('C',0,0,0);keybd_event('C',0,2,0);keybd_event(17,0,2,0);
 for(int i=0;i<50 && GetClipboardSequenceNumber()==before;i++)Sleep(20);
 if(GetClipboardSequenceNumber()==before || !glint(h))exit(6);
 Sleep(100);
 if(!OpenClipboard(0))exit(1);
 P drop=GetClipboardData(15);
 U count=drop?DragQueryFileW(drop,-1,0,0):0;
 printf("%u %u\n",GetClipboardSequenceNumber(),count);
 for(U i=0;i<count;i++){
 if(!DragQueryFileW(drop,i,buf,32768))exit(2);
 if(!WideCharToMultiByte(65001,0,buf,-1,text,sizeof text,0,0))exit(3);
 printf("%s\n",text);
 }
 CloseClipboard();exit(0);
}
