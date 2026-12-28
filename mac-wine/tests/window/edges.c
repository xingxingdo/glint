typedef void *P;
typedef long long L;
typedef struct {int left,top,right,bottom;} Rect;
#define API __declspec(dllimport)
API P FindWindowW(P,P);
API int GetWindowRect(P,Rect *);
API int GetClientRect(P,Rect *);
API int ClientToScreen(P,Rect *);
API int GetWindowLongW(P,int);
API unsigned GetDpiForWindow(P);
API L SendMessageTimeoutW(P,unsigned,L,L,unsigned,unsigned,L*);
API int printf(const char *,...);
API void exit(int);
static int hit(P h,int x,int y){
 L result=0;
 if(!SendMessageTimeoutW(h,0x84,0,((x&65535)|((y&65535u)<<16)),2,1500,&result))exit(5);
 return (int)result;
}
void start(void){
 P h=FindWindowW(0,L"Glint");
 Rect r,c;
 if(!h || !GetWindowRect(h,&r) || !GetClientRect(h,&c)) exit(4);
 ClientToScreen(h,&c);
 printf("Window %d %d %d %d client %d %d %d %d style=%x dpi=%u\n",r.left,r.top,r.right,r.bottom,c.left,c.top,c.right,c.bottom,GetWindowLongW(h,-16),GetDpiForWindow(h));
 int midX=(r.left+r.right)/2,midY=(r.top+r.bottom)/2;
 printf("inset L R T B TL TR BL BR\n");
 for(int i=0;i<=54;i++){
   int x=r.left+i,y=r.top+i,a=r.right-i-1,b=r.bottom-i-1;
   printf("%d %d %d %d %d %d %d %d %d\n",i,hit(h,x,midY),hit(h,a,midY),hit(h,midX,y),hit(h,midX,b),hit(h,x,y),hit(h,a,y),hit(h,x,b),hit(h,a,b));
 }
 // Title buttons, settings, scroll thumb and content must not become grips.
 printf("controls %d %d %d %d %d %d\n", hit(h,r.right-20,r.top+24),
        hit(h,r.right-54,r.top+24),hit(h,r.right-88,r.top+24),
        hit(h,r.left+26,r.bottom-26),hit(h,r.right-10,midY),hit(h,midX,midY));
 printf("wings %d %d %d %d %d %d\n",hit(h,r.left+28,r.top+10),
        hit(h,r.right-28,r.top+10),hit(h,r.left+10,r.bottom-28),
        hit(h,r.right-28,r.bottom-28),hit(h,r.right-12,r.top+68),hit(h,r.right-12,r.bottom-38));
 exit(0);
}
