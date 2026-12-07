
%% Trainxraymodel.m
% Four-class chest X-ray classifier using pretrained SqueezeNet.
% Educational prototype only. Not for clinical diagnosis.

clear; clc; close all;
rng(42);

%% 1. Paths
srcDir = "D:\PROJECTS\Mini Project\MedicalImageProject\matlab\dataset_source";
projectDir = "D:\PROJECTS\Mini Project\MedicalImageProject\LungDiseaseProject";
matlabDir = fullfile(projectDir, "matlab");
cacheDir = fullfile(matlabDir, "dataset_enhanced");
inSize = [224 224];

assert(isfolder(srcDir), "Dataset folder not found: %s", srcDir);
assert(isfolder(matlabDir), "MATLAB project folder not found: %s", matlabDir);

%% 2. Load source images (common image extensions only)
src = imageDatastore(srcDir, ...
    IncludeSubfolders=true, ...
    LabelSource="foldernames", ...
    FileExtensions=[".png",".jpg",".jpeg",".bmp",".tif",".tiff"]);

disp("Original dataset counts:");
disp(countEachLabel(src));

expectedClasses = ["NORMAL","PNEUMONIA", ...
    "PleuralEffusion","Tuberculosis"];
actualClasses = string(categories(src.Labels));

assert(numel(actualClasses)==4, ...
    "Expected exactly four class folders.");

for k = 1:numel(expectedClasses)
    assert(any(strcmpi(actualClasses,expectedClasses(k))), ...
        "Missing class folder: %s",expectedClasses(k));
end

%% 3. Create enhanced-image cache
% A marker is written only after every image has been processed.
markerFile = fullfile(cacheDir,"_CACHE_COMPLETE.txt");

if ~isfile(markerFile)

    % Delete only the generated cache, never the source dataset.
    if isfolder(cacheDir)
        warning("Incomplete enhanced cache found. Rebuilding it.");
        rmdir(cacheDir,"s");
    end
    mkdir(cacheDir);

    failedFiles = strings(0,1);
    fprintf("\nEnhancing %d images...\n",numel(src.Files));

    for i = 1:numel(src.Files)
        label = string(src.Labels(i));
        outFolder = fullfile(cacheDir,label);

        if ~isfolder(outFolder)
            mkdir(outFolder);
        end

        [~,baseName] = fileparts(src.Files{i});
        outFile = fullfile(outFolder,baseName+".png");

        try
            I = imread(src.Files{i});
            Ienhanced = enhanceXray(I,inSize);
            imwrite(Ienhanced,outFile);
        catch ME
            failedFiles(end+1,1) = string(src.Files{i}); %#ok<SAGROW>
            warning("Failed: %s\n%s",src.Files{i},ME.message);
        end

        if mod(i,100)==0 || i==numel(src.Files)
            fprintf("Processed %d / %d\n",i,numel(src.Files));
        end
    end

    if ~isempty(failedFiles)
        disp("Images that failed:");
        disp(failedFiles(1:min(10,numel(failedFiles))));
        error("Cache creation failed. Fix the errors before training.");
    end

    fid = fopen(markerFile,"w");
    assert(fid~=-1,"Could not write cache completion marker.");
    fprintf(fid,"Cache completed successfully.\n");
    fclose(fid);
else
    disp("Using existing completed enhanced cache.");
end

%% 4. Load enhanced images
imds = imageDatastore(cacheDir, ...
    IncludeSubfolders=true, ...
    LabelSource="foldernames", ...
    FileExtensions=".png");

disp("Enhanced dataset counts:");
disp(countEachLabel(imds));

assert(numel(imds.Files)==numel(src.Files), ...
    "Source and enhanced image counts do not match.");

classNames = categories(imds.Labels);
numClasses = numel(classNames);

assert(numClasses==4,"Enhanced dataset must have four classes.");

%% 5. Split into training, validation and test sets
[imdsTrain,imdsVal,imdsTest] = splitEachLabel( ...
    imds,0.70,0.15,"randomized");

disp("Training split:");
disp(countEachLabel(imdsTrain));
disp("Validation split:");
disp(countEachLabel(imdsVal));
disp("Test split:");
disp(countEachLabel(imdsTest));

%% 6. Data augmentation
% No horizontal flip; apply small geometric variations.
augmenter = imageDataAugmenter( ...
    RandRotation=[-7 7], ...
    RandXTranslation=[-10 10], ...
    RandYTranslation=[-10 10], ...
    RandXScale=[0.9 1.1], ...
    RandYScale=[0.9 1.1]);

augTrain = augmentedImageDatastore(inSize,imdsTrain, ...
    DataAugmentation=augmenter, ...
    ColorPreprocessing="none");

augVal = augmentedImageDatastore(inSize,imdsVal, ...
    ColorPreprocessing="none");

augTest = augmentedImageDatastore(inSize,imdsTest, ...
    ColorPreprocessing="none");

%% 7. Load pretrained SqueezeNet
fprintf("\nLoading pretrained SqueezeNet...\n");

try
    net = imagePretrainedNetwork( ...
        "squeezenet",NumClasses=numClasses);
catch ME
    fprintf(2,"SqueezeNet load error:\n%s\n",ME.message);
    rethrow(ME);
end

%% 8. Training configuration
options = trainingOptions("adam", ...
    InitialLearnRate=1e-4, ...
    MiniBatchSize=16, ...
    MaxEpochs=10, ...
    LearnRateSchedule="piecewise", ...
    LearnRateDropFactor=0.3, ...
    LearnRateDropPeriod=4, ...
    Shuffle="every-epoch", ...
    ValidationData=augVal, ...
    ValidationFrequency=50, ...
    ValidationPatience=4, ...
    OutputNetwork="best-validation", ...
    Metrics="accuracy", ...
    Plots="training-progress", ...
    Verbose=true, ...
    ExecutionEnvironment="auto");

%% 9. Train the network
fprintf("\nStarting SqueezeNet training...\n");

net = trainnet(augTrain,net,"crossentropy",options);

%% 10. Test the trained model
fprintf("\nEvaluating held-out test images...\n");

scores = minibatchpredict(net,augTest);
scores = gather(scores);

YPred = scores2label(scores,classNames);
YTrue = imdsTest.Labels;

testAccuracy = mean(YPred==YTrue);

fprintf("\nTest accuracy: %.2f%%\n",100*testAccuracy);

figure;
confusionchart(YTrue,YPred, ...
    Normalization="row-normalized", ...
    Title="SqueezeNet Test Confusion Matrix");

%% 11. Per-class metrics
fprintf("\n%-20s %8s %8s %8s %8s %8s\n", ...
    "Class","Sens","Spec","Prec","F1","AUC");

for k = 1:numClasses
    actual = (YTrue==classNames{k});
    predicted = (YPred==classNames{k});

    TP = sum(actual & predicted);
    FN = sum(actual & ~predicted);
    FP = sum(~actual & predicted);
    TN = sum(~actual & ~predicted);

    sensitivity = TP/max(TP+FN,1);
    specificity = TN/max(TN+FP,1);
    precision = TP/max(TP+FP,1);
    F1 = 2*precision*sensitivity/max(precision+sensitivity,eps);

    try
        [~,~,~,AUC] = perfcurve(actual,scores(:,k),true);
    catch
        AUC = NaN;
    end

    fprintf("%-20s %8.3f %8.3f %8.3f %8.3f %8.3f\n", ...
        classNames{k},sensitivity,specificity,precision,F1,AUC);
end

%% 12. Save trained model and metadata
matFile = fullfile(matlabDir,"xrayNet.mat");
onnxFile = fullfile(matlabDir,"xray_model.onnx");

save(matFile,"net","classNames","inSize","testAccuracy");
fprintf("\nSaved MATLAB model:\n%s\n",matFile);

%% 13. Attempt ONNX export
try
    exportONNXNetwork(net,onnxFile);
    fprintf("Saved ONNX model:\n%s\n",onnxFile);
catch ME
    warning("ONNX export failed: %s",ME.message);
    fprintf("MATLAB model was saved; ONNX export needs troubleshooting.\n");
end

fprintf("\nTraining script finished.\n");

function result = predictXray(imagePath)
% PREDICTXRAY Classify a chest X-ray using the saved SqueezeNet model.
% Educational prototype only. Not for clinical diagnosis.

    % Find this function's folder and load the trained model
    matlabDir = fileparts(mfilename("fullpath"));
    modelPath = fullfile(matlabDir, "xrayNet.mat");

    if ~isfile(modelPath)
        error("Trained model not found: %s", modelPath);
    end

    modelData = load(modelPath, "net", "classNames", "inSize");
    net = modelData.net;
    classNames = modelData.classNames;
    inSize = modelData.inSize;

    % Validate and read the input image
    if ~isfile(imagePath)
        error("Image file not found: %s", imagePath);
    end

    I = imread(imagePath);

    % Use the same enhancement function as training
    Ienhanced = enhanceXray(I, inSize);
    inputImage = single(Ienhanced);

    % Run prediction
    scores = minibatchpredict(net, inputImage);
    scores = gather(scores);
    scores = scores(1, :);

    [modelScore, idx] = max(scores);
    predictedClass = classNames{idx};

    % Return structured output
    result = struct();
    result.predictedClass = string(predictedClass);
    result.modelScore = double(modelScore);
    result.scorePercent = double(modelScore * 100);
    result.classNames = string(classNames);
    result.classScores = double(scores);
    result.note = "Educational prototype only; not a medical diagnosis.";
end
