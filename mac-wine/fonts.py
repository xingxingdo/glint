# Forward all other methods to the same interface on DirectWriteCore.
for i in range(90):
 print(f'__attribute__((naked)) static void pass{i}(void){{__asm__("movq 8(%rcx),%rcx;movq (%rcx),%rax;jmp *{8*i}(%rax)");}}')
for name,n,overrides in [('factory',48,{38:'sys',37:'custom',15:'format',31:'analyze',18:'makeLayout'}),('collection',9,{7:'getSet'}),('fontset',13,{11:'match',4:'getRef'}),('reference',17,{3:'getFace'}),('layout',90,{30:'setCollection'}),('face',49,{44:'mode'})]:
 overrides.update({1:'retain',2:'release'})
 print('static P '+name+'['+str(n)+']={'+','.join(overrides.get(i,'pass'+str(i)) for i in range(n))+'};')
