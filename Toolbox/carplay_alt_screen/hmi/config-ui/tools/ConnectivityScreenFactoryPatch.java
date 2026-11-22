import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassVisitor;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.MethodVisitor;
import org.objectweb.asm.Opcodes;

/**
 * Inject the V6 menu callbacks into the CN stock ConnectivityScreenFactory.
 * The patch adds a static callback immediately before each matching ARETURN.
 */
public final class ConnectivityScreenFactoryPatch {
    private static final String OWNER =
        "de/audi/tghu/connectivity/hmi/evohigh/ConnectivityScreenFactory";
    private static final String UI_OWNER =
        "com/luka/carplay/connectivity/CarPlayConfigUi";

    private ConnectivityScreenFactoryPatch() {}

    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            throw new IllegalArgumentException("usage: input.class output.class");
        }
        InputStream in = new FileInputStream(args[0]);
        ClassReader reader;
        try { reader = new ClassReader(in); } finally { in.close(); }
        ClassWriter writer = new ClassWriter(reader, ClassWriter.COMPUTE_MAXS);
        ClassVisitor visitor = new ClassVisitor(Opcodes.ASM9, writer) {
            public MethodVisitor visitMethod(int access, String name, String descriptor,
                                             String signature, String[] exceptions) {
                MethodVisitor base = super.visitMethod(
                    access, name, descriptor, signature, exceptions);
                final String methodName = name;
                final String methodDescriptor = descriptor;
                return new MethodVisitor(Opcodes.ASM9, base) {
                    public void visitInsn(int opcode) {
                        if (opcode == Opcodes.ARETURN) {
                            if ("getOptionDrawers".equals(methodName)
                                    && "(I)[Lde/audi/atip/hmi/view/IDrawerController;"
                                        .equals(methodDescriptor)) {
                                super.visitInsn(Opcodes.DUP);
                                super.visitVarInsn(Opcodes.ALOAD, 0);
                                super.visitMethodInsn(
                                    Opcodes.INVOKEVIRTUAL, OWNER, "getFramework",
                                    "()Lde/audi/atip/base/IFrameworkAccess;", false);
                                super.visitVarInsn(Opcodes.ILOAD, 1);
                                super.visitMethodInsn(
                                    Opcodes.INVOKESTATIC, UI_OWNER, "patchDrawerArray",
                                    "([Lde/audi/atip/hmi/view/IDrawerController;"
                                        + "Lde/audi/atip/base/IFrameworkAccess;I)"
                                        + "[Lde/audi/atip/hmi/view/IDrawerController;",
                                    false);
                            } else if ("createScreen".equals(methodName)
                                    && "(II)Lde/audi/atip/hmi/view/Screen;"
                                        .equals(methodDescriptor)) {
                                super.visitInsn(Opcodes.DUP);
                                super.visitVarInsn(Opcodes.ALOAD, 0);
                                super.visitMethodInsn(
                                    Opcodes.INVOKEVIRTUAL, OWNER, "getFramework",
                                    "()Lde/audi/atip/base/IFrameworkAccess;", false);
                                super.visitVarInsn(Opcodes.ILOAD, 1);
                                super.visitVarInsn(Opcodes.ILOAD, 2);
                                super.visitMethodInsn(
                                    Opcodes.INVOKESTATIC, UI_OWNER, "patchScreen",
                                    "(Lde/audi/atip/hmi/view/Screen;"
                                        + "Lde/audi/atip/base/IFrameworkAccess;II)"
                                        + "Lde/audi/atip/hmi/view/Screen;",
                                    false);
                            }
                        }
                        super.visitInsn(opcode);
                    }
                };
            }
        };
        reader.accept(visitor, 0);
        OutputStream out = new FileOutputStream(new File(args[1]));
        try { out.write(writer.toByteArray()); } finally { out.close(); }
    }
}
