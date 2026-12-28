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
static int createView(Ptr self, Ptr frame, Ptr window, Ptr iid, Ptr *out) { *out=&view; return 0; }
static int getUpdate(Ptr self, Ptr iid, Ptr *out) { *out=&update; return 0; }
static Ptr manager_methods[]={BASE,ok,ok,unsupported,unsupported,getUpdate,createView,unsupported};
static Ptr manager=manager_methods;
static int create(Ptr self, Ptr outer, Ptr iid, Ptr *out) { *out=&manager; return 0; }
static Ptr factory_methods[]={BASE,create,ok};
static Ptr factory=factory_methods;
__declspec(dllexport) int DllGetClassObject(Ptr cls,Ptr iid,Ptr *out) { *out=&factory; return 0; }
__declspec(dllexport) int DllCanUnloadNow(void) { return 1; }
