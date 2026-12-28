// DirectWriteCore adapter for the subset of COM interfaces used by GPUI.
typedef void *P;
typedef unsigned U;
typedef struct { P *v; P inner; volatile int refs; } Object;
__declspec(dllimport) int DWriteCoreCreateFactory(int,P,P*);
__declspec(dllimport) P malloc(unsigned long long);
__declspec(dllimport) void free(P);
static P layout[90], factory[48], collection[9], fontset[13], reference[17], face[49];
#define CALL(p,i) ((int(*)(P,...))(*(P**)p)[i])
static int wrap(int hr,P *out,P *table){
 if(hr<0||!out||!*out)return hr;
 Object *o=malloc(sizeof *o);
 if(!o){CALL(*out,2)(*out);*out=0;return 0x8007000e;}
 o->v=table;o->inner=*out;o->refs=1;*out=o;return hr;
}
static U retain(Object *o){return __atomic_add_fetch(&o->refs,1,__ATOMIC_RELAXED);}
static U release(Object *o){
 U refs=__atomic_sub_fetch(&o->refs,1,__ATOMIC_ACQ_REL);
 if(!refs){CALL(o->inner,2)(o->inner);free(o);}return refs;
}
static int sys(Object *o,int download,P *out,int update){
 return wrap(CALL(o->inner,38)(o->inner,download,out,update),out,collection);
}
static int custom(Object *o,P set,P *out){
 return wrap(CALL(o->inner,37)(o->inner,set,out),out,collection);
}
static int getSet(Object *o,P *out){return wrap(CALL(o->inner,7)(o->inner,out),out,fontset);}
static int match(Object *o,P name,int weight,int stretch,int style,P *out){
 return wrap(CALL(o->inner,11)(o->inner,name,weight,stretch,style,out),out,fontset);
}
static int getRef(Object *o,U idx,P *out){return wrap(CALL(o->inner,4)(o->inner,idx,out),out,reference);}
static int getFace(Object *o,P *out){return wrap(CALL(o->inner,3)(o->inner,out),out,face);}
static int mode(Object *o,float em,float dx,float dy,P transform,int sideways,int threshold,int measure,P params,U *render,U *grid){
 if(!params && render && grid){*render=5;*grid=0;return 0;}
 return ((int(*)(P,float,float,float,P,int,int,int,P,U*,U*))(*(P**)o->inner)[44])(o->inner,em,dx,dy,transform,sideways,threshold,measure,params,render,grid);
}
int _fltused;
static int format(Object *o,P name,Object *fonts,int weight,int style,int stretch,float size,P locale,P *out){
 return ((int(*)(P,P,P,int,int,int,float,P,P))(*(P**)o->inner)[15])(o->inner,name,fonts && fonts->v==collection ? fonts->inner : fonts,weight,style,stretch,size,locale,out);
}
typedef struct {Object *font; float size; U count; P indices,advances,offsets; U sideways,bidi;} Run;
static int analyze(Object *o,Run *run,P transform,int render,int measure,int grid,int aa,float x,float y,P *out){
 Run r=*run;if(r.font && r.font->v==face)r.font=r.font->inner;
 return ((int(*)(P,P,P,int,int,int,int,float,float,P))(*(P**)o->inner)[31])(o->inner,&r,transform,render,measure,grid,aa,x,y,out);
}
__declspec(dllexport) int DWriteCreateFactory(int type,P iid,P *out){
 return wrap(DWriteCoreCreateFactory(type,iid,out),out,factory);
}
static int makeLayout(Object *o,P text,U len,P fmt,float w,float h,P *out){
 int result=((int(*)(P,P,U,P,float,float,P))(*(P**)o->inner)[18])(o->inner,text,len,fmt,w,h,out);
 return wrap(result,out,layout);
}
static int setCollection(Object *o,Object *c,unsigned long long range){
 return CALL(o->inner,30)(o->inner,c && c->v==collection ? c->inner : c,range);
}
#include "interfaces.inc"
