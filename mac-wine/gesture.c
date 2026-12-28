// Minimal mouse-only DirectManipulation adapter for GPUI under Wine.
// No touch contacts or gesture events. Objects live for this process.
typedef void *Ptr;
static int ok(Ptr self, ...) { return 0; }
static int unsupported(Ptr self, ...) { return 0x80004001; }
static int ref(Ptr self) { return 2; }
static int query(Ptr self, Ptr iid, Ptr *out) { *out=self; return 0; }
#define BASE query,ref,ref
static int add(Ptr self, Ptr window, Ptr handler, unsigned *cookie) { *cookie=1; return 0; }
static Ptr view_methods[]={BASE,ok,ok,unsupported,ok,ok,unsupported,unsupported,unsupported,unsupported,ok,
unsupported,unsupported,unsupported,unsupported,unsupported,unsupported,ok,ok,ok,ok,ok,ok,add,ok,ok,ok,ok,ok};
static Ptr view=view_methods;
static Ptr update_methods[]={BASE,unsupported,unsupported,ok};
static Ptr update=update_methods;
__declspec(dllimport) long GetWindowLongW(Ptr,int);
__declspec(dllimport) long SetWindowLongW(Ptr,int,long);
__declspec(dllimport) int SetWindowPos(Ptr,Ptr,int,int,int,int,unsigned);
// Wine hides three pixels of the Win32 frame outside the visible Mac window.
// Hit-test the full frame before GPUI dispatches to the file or titlebar below.
typedef long long Result;
typedef unsigned long long Word;
typedef struct { int left, top, right, bottom; } Frame;
typedef Result (*WindowHook)(Ptr,unsigned,Word,Result,Word,Word);
#define API __declspec(dllimport)
API int GetWindowRect(Ptr,Frame *);
API unsigned GetDpiForWindow(Ptr);
API int IsZoomed(Ptr);
API short GetKeyState(int);
API int PostMessageW(Ptr,unsigned,Word,Result);
API int IsIconic(Ptr);
API int SetWindowSubclass(Ptr,WindowHook,Word,Word);
API int RemoveWindowSubclass(Ptr,WindowHook,Word);
API Result DefSubclassProc(Ptr,unsigned,Word,Result);
API Result DefWindowProcW(Ptr,unsigned,Word,Result);

typedef struct { unsigned size; Frame bounds, work; unsigned flags; } Monitor;
typedef struct { int x,y; } Pair;
typedef struct { Pair reserved, size, position, minTrack, maxTrack; } Limits;
API Ptr MonitorFromWindow(Ptr,unsigned);
API int GetMonitorInfoW(Ptr,Monitor *);

enum { WM_KILLFOCUS=8, WM_CANCELMODE=0x1f, WM_LBUTTONUP=0x202,
       WM_SYSCOMMAND=0x112, SC_RESTORE=0xf120, SC_MAXIMIZE=0xf030,
       WM_GETMINMAXINFO=0x24, WM_NCHITTEST=0x84, WM_NCDESTROY=0x82, WM_NCLBUTTONDOWN=0xa1,
       WM_NCLBUTTONUP=0xa2, WM_NCLBUTTONDBLCLK=0xa3, HTMAXBUTTON=9, WM_SETCURSOR=0x20, WS_THICKFRAME=0x40000,
       HTLEFT=10, HTRIGHT, HTTOP, HTTOPLEFT, HTTOPRIGHT, HTBOTTOM,
       HTBOTTOMLEFT, HTBOTTOMRIGHT };
static int resizeHit(Ptr window,Result point) {
    Frame r;
    if (!(GetWindowLongW(window,-16) & WS_THICKFRAME) || IsZoomed(window) ||
        IsIconic(window) || !GetWindowRect(window,&r)) return 0;
    int x=(short)point, y=(short)(point>>16);
    int l=x-r.left, t=y-r.top, right=r.right-x-1, b=r.bottom-y-1;
    if (l<0 || t<0 || right<0 || b<0) return 0;
    unsigned dpi=GetDpiForWindow(window);
    if (!dpi) dpi=96;
    // Option lets the user aim well inside a border, even over the scrollbar.
    // Without it, keep the scroll thumb and the title and settings controls clickable.
    int assist=(GetKeyState(0x12) & 0x8000) != 0;
    int edge=((assist ? 36 : 16)*dpi+48)/96;
    int corner=((assist ? 52 : 34)*dpi+48)/96;
    int narrow=assist ? edge : (9*dpi+48)/96;
    int cap=assist ? edge : (14*dpi+48)/96;
    int rightGrip=(right<narrow || ((t<(int)dpi || b<(int)(44*dpi/96)) && right<cap));
    if (l<corner && t<corner && (l<edge || t<cap)) return HTTOPLEFT;
    if (right<corner && t<corner && (right<cap || t<cap)) return HTTOPRIGHT;
    if (l<corner && b<corner && (l<edge || b<edge)) return HTBOTTOMLEFT;
    if (right<corner && b<corner) return HTBOTTOMRIGHT;
    if (l<edge) return HTLEFT;
    if (rightGrip) return HTRIGHT;
    if (t<cap) return HTTOP;
    if (b<edge) return HTBOTTOM;
    return 0;
}
API unsigned GetEnvironmentVariableW(const unsigned short *,unsigned short *,unsigned);
API Ptr CreateFileW(const unsigned short *,unsigned,unsigned,Ptr,unsigned,unsigned,Ptr);
API int WriteFile(Ptr,const void *,unsigned,unsigned *,Ptr);
API int CloseHandle(Ptr);

// Wine's GetWindowPlacement reports workspace coordinates but this build
// restores the same values as screen coordinates. Record the true closing
// rect privately. Only the launcher may reconcile Glint's saved normal rect.
static void recordPlacement(Ptr window) {
    struct { Frame rect; Pair offset; } snapshot;
    Monitor mon;
    mon.size=sizeof mon;
    if (IsZoomed(window) || IsIconic(window) || !GetWindowRect(window,&snapshot.rect) ||
        !GetMonitorInfoW(MonitorFromWindow(window,2),&mon)) return;
    snapshot.offset.x=mon.work.left-mon.bounds.left;
    snapshot.offset.y=mon.work.top-mon.bounds.top;
    if (!(snapshot.offset.x || snapshot.offset.y)) return;
    unsigned short path[1024];
    unsigned n=GetEnvironmentVariableW(L"GLINT_MAC_MEDIA",path,1000);
    if (!n || n>=1000) return;
    const unsigned short *suffix=L"\\placement";
    do {path[n++]=*suffix;} while (*suffix++);
    Ptr file=CreateFileW(path,0x40000000,0,0,2,0x80,0);
    if (file==(Ptr)-1) return;
    unsigned written;
    WriteFile(file,&snapshot,sizeof snapshot,&written,0);
    CloseHandle(file);
}
static Result frameProc(Ptr window,unsigned msg,Word wp,Result lp,Word id,Word data) {
    if (msg==0x10) recordPlacement(window); // WM_CLOSE
    // Use Wine system commands, as for double-clicking the title bar.
    // Only toggle after pressing and releasing on the same control.
    if (msg==WM_NCLBUTTONDOWN && wp==HTMAXBUTTON) {
        SetWindowSubclass(window,frameProc,id,1);
        return 0;
    }
    if (data && (msg==WM_NCLBUTTONUP || msg==WM_LBUTTONUP || msg==WM_CANCELMODE || msg==WM_KILLFOCUS)) {
        SetWindowSubclass(window,frameProc,id,0);
        if (msg==WM_NCLBUTTONUP && wp==HTMAXBUTTON) {
            PostMessageW(window,WM_SYSCOMMAND,IsZoomed(window) ? SC_RESTORE : SC_MAXIMIZE,0);
            return 0;
        }
    }
    if (msg==WM_GETMINMAXINFO) {
        // Wine otherwise maximizes the captionless window over the macOS menu and Dock.
        // Preserve GPUI's min/max tracking constraints and use the current display.
        Result result=DefSubclassProc(window,msg,wp,lp);
        Monitor screen;
        screen.size=sizeof screen;
        if (lp && (GetWindowLongW(window,-16) & WS_THICKFRAME) &&
            GetMonitorInfoW(MonitorFromWindow(window,2),&screen)) {
            Limits *limits=(Limits *)lp;
            Frame work=screen.work;
            limits->position.x=work.left-screen.bounds.left;
            limits->position.y=work.top-screen.bounds.top;
            limits->size.x=work.right-work.left;
            limits->size.y=work.bottom-work.top;
        }
        return result;
    }
    if (msg==WM_NCHITTEST) {
        int hit=resizeHit(window,lp);
        if (hit) return hit;
    } else if (msg==WM_NCLBUTTONDOWN || msg==WM_NCLBUTTONDBLCLK || msg==WM_SETCURSOR) {
        unsigned hit=msg==WM_SETCURSOR ? (unsigned short)lp : (unsigned)wp;
        if (hit>=HTLEFT && hit<=HTBOTTOMRIGHT)
            return DefWindowProcW(window,msg,wp,lp);
    } else if (msg==WM_NCDESTROY) {
        RemoveWindowSubclass(window,frameProc,id);
    }
    return DefSubclassProc(window,msg,wp,lp);
}
static int createView(Ptr self, Ptr frame, Ptr window, Ptr iid, Ptr *out) {
 long style=GetWindowLongW(window,-16);
 if ((style & 0xc00000)==0xc00000) {
   SetWindowLongW(window,-16,style & ~0xc00000);
   SetWindowPos(window,0,0,0,0,0,0x37);
 }
 if (style & WS_THICKFRAME) SetWindowSubclass(window,frameProc,1,0);
 *out=&view; return 0; }
static int getUpdate(Ptr self, Ptr iid, Ptr *out) { *out=&update; return 0; }
static Ptr manager_methods[]={BASE,ok,ok,unsupported,unsupported,getUpdate,createView,unsupported};
static Ptr manager=manager_methods;
static int create(Ptr self, Ptr outer, Ptr iid, Ptr *out) { *out=&manager; return 0; }
static Ptr factory_methods[]={BASE,create,ok};
static Ptr factory=factory_methods;
__declspec(dllexport) int DllGetClassObject(Ptr cls,Ptr iid,Ptr *out) { *out=&factory; return 0; }
__declspec(dllexport) int DllCanUnloadNow(void) { return 1; }
